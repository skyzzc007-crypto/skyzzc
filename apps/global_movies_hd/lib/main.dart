import 'dart:convert';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

void main() => runApp(const GlobalMoviesApp());

const bg = Color(0xFF090D16), panel = Color(0xFF151C2B), gold = Color(0xFFFFC857);

class GlobalMoviesApp extends StatelessWidget {
  const GlobalMoviesApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '全球影视 HD', debugShowCheckedModeBanner: false,
    theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme.fromSeed(seedColor: gold, brightness: Brightness.dark), useMaterial3: true),
    home: const Shell(),
  );
}

class Film {
  const Film(this.id, this.title, this.overview, this.poster, this.backdrop, this.date, this.score, this.type);
  final int id;
  final String title, overview, date, type;
  final String? poster, backdrop;
  final double score;
  factory Film.from(Map<String,dynamic> j, String type) => Film(
    (j['id'] as num?)?.toInt() ?? 0,
    (j['title'] ?? j['name'] ?? '未命名').toString(),
    (j['overview'] ?? '').toString(), j['poster_path'] as String?,
    j['backdrop_path'] as String?, (j['release_date'] ?? j['first_air_date'] ?? '').toString(),
    (j['vote_average'] as num?)?.toDouble() ?? 0, type);
  factory Film.saved(Map<String,dynamic> j) => Film.from(j, (j['type'] ?? 'movie').toString());
  String get year => date.length >= 4 ? date.substring(0,4) : '年份未知';
  String get posterUrl => poster == null ? '' : 'https://image.tmdb.org/t/p/w500' + poster!;
  String get backdropUrl => backdrop == null ? '' : 'https://image.tmdb.org/t/p/w1280' + backdrop!;
  Map<String,dynamic> toJson() => {'id':id,'title':title,'overview':overview,'poster_path':poster,'backdrop_path':backdrop,'release_date':date,'vote_average':score,'type':type};
}

class Tmdb {
  Tmdb(this.key, this.region);
  final String key, region;
  Future<Map<String,dynamic>> get(String path, [Map<String,String> extra = const {}]) async {
    if (key.trim().isEmpty) throw Exception('请先在「我的」页面填写 TMDB API Key。');
    final uri = Uri.https('api.themoviedb.org', '/3' + path,
      {'api_key':key.trim(),'language':'zh-CN','region':region,...extra});
    final client = HttpClient();
    try {
      final req = await client.getUrl(uri);
      final res = await req.close();
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        if (res.statusCode == 401) throw Exception('TMDB API Key 无效，请检查设置。');
        throw Exception('影视数据服务暂时不可用，HTTP ' + res.statusCode.toString());
      }
      final data = jsonDecode(body);
      if (data is! Map<String,dynamic>) throw Exception('影视数据格式异常。');
      return data;
    } finally { client.close(force:true); }
  }
  Future<List<Film>> list(String path, String type) async {
    final data = await get(path);
    return ((data['results'] as List?) ?? []).whereType<Map<String,dynamic>>().map((e)=>Film.from(e,type)).toList();
  }
  Future<List<Film>> search(String q) async {
    final data = await get('/search/multi', {'query':q,'include_adult':'false'});
    return ((data['results'] as List?) ?? []).whereType<Map<String,dynamic>>()
      .where((e)=>e['media_type']=='movie'||e['media_type']=='tv')
      .map((e)=>Film.from(e,(e['media_type'] ?? 'movie').toString())).toList();
  }
  Future<List<Map<String,dynamic>>> providers(Film film) async {
    final kind = film.type == 'tv' ? 'tv' : 'movie';
    final data = await get('/' + kind + '/' + film.id.toString() + '/watch/providers');
    final regions = data['results'] as Map<String,dynamic>? ?? {};
    final r = regions[region] as Map<String,dynamic>? ?? {};
    final out = <Map<String,dynamic>>[];
    for (final bucket in ['flatrate','free','ads','rent','buy']) {
      for (final p in (r[bucket] as List? ?? [])) {
        if (p is Map<String,dynamic>) out.add({...p,'availability':bucket});
      }
    }
    return out;
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override State<Shell> createState()=>_ShellState();
}
class _ShellState extends State<Shell> {
  int tab=0; String keyValue='', region='JP'; List<Film> favorites=[];
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    final p=await SharedPreferences.getInstance();
    if(!mounted)return;
    setState((){
      keyValue=p.getString('tmdb_key')??'';
      region=p.getString('region')??'JP';
      favorites=(p.getStringList('favorites')??[]).map((s)=>Film.saved(jsonDecode(s) as Map<String,dynamic>)).toList();
    });
  }
  Future<void> save(String k,String r) async {
    final p=await SharedPreferences.getInstance(); await p.setString('tmdb_key',k); await p.setString('region',r);
    if(mounted)setState(() { keyValue=k; region=r; });
  }
  Future<void> favorite(Film f) async {
    final list=[...favorites];
    if(list.any((x)=>x.id==f.id&&x.type==f.type)){list.removeWhere((x)=>x.id==f.id&&x.type==f.type);}else{list.add(f);}
    final p=await SharedPreferences.getInstance(); await p.setStringList('favorites',list.map((x)=>jsonEncode(x.toJson())).toList());
    if(mounted)setState(()=>favorites=list);
  }
  @override Widget build(BuildContext context) {
    final api=Tmdb(keyValue,region);
    return Scaffold(
      body: IndexedStack(index:tab,children:[
        Discover(api:api,onFavorite:favorite),
        Search(api:api,onFavorite:favorite),
        Favorites(items:favorites,onFavorite:favorite),
        Settings(keyValue:keyValue,region:region,onSave:save),
      ]),
      bottomNavigationBar: NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),
        backgroundColor:const Color(0xFF101725),indicatorColor:gold.withValues(alpha:.18),
        destinations:const [
          NavigationDestination(icon:Icon(Icons.movie_outlined),label:'发现'),
          NavigationDestination(icon:Icon(Icons.search),label:'搜索'),
          NavigationDestination(icon:Icon(Icons.favorite_border),label:'收藏'),
          NavigationDestination(icon:Icon(Icons.person_outline),label:'我的'),
        ]),
    );
  }
}

class Discover extends StatefulWidget {
  const Discover({super.key,required this.api,required this.onFavorite});
  final Tmdb api; final Future<void> Function(Film) onFavorite;
  @override State<Discover> createState()=>_DiscoverState();
}
class _DiscoverState extends State<Discover>{
  late Future<List<List<Film>>> future;
  @override void initState(){super.initState();future=load();}
  @override void didUpdateWidget(covariant Discover old){super.didUpdateWidget(old);if(old.api.key!=widget.api.key||old.api.region!=widget.api.region)future=load();}
  Future<List<List<Film>>> load()=>Future.wait([
    widget.api.list('/trending/movie/week','movie'),
    widget.api.list('/movie/now_playing','movie'),
    widget.api.list('/movie/upcoming','movie'),
    widget.api.list('/tv/on_the_air','tv'),
  ]);
  Future<void> refresh()async=>setState(()=>future=load());
  @override Widget build(BuildContext context)=>SafeArea(child:RefreshIndicator(onRefresh:refresh,child:ListView(padding:const EdgeInsets.only(bottom:24),children:[
    Padding(padding:const EdgeInsets.fromLTRB(18,16,18,8),child:Row(children:[const Icon(Icons.local_movies,color:gold,size:28),const SizedBox(width:8),const Text('全球影视 HD',style:TextStyle(fontSize:22,fontWeight:FontWeight.w800)),const Spacer(),IconButton(onPressed:refresh,icon:const Icon(Icons.refresh))])),
    FutureBuilder<List<List<Film>>>(future:future,builder:(context,s){
      if(widget.api.key.isEmpty)return const SetupPrompt();
      if(s.hasError)return Center(child:Padding(padding:const EdgeInsets.all(24),child:Text(s.error.toString())));
      if(!s.hasData)return const Padding(padding:EdgeInsets.all(48),child:Center(child:CircularProgressIndicator(color:gold)));
      final d=s.data!;
      return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        if(d[0].isNotEmpty) HeroFilm(film:d[0].first,onFavorite:widget.onFavorite),
        Section(title:'本周热门',items:d[0],onFavorite:widget.onFavorite),
        Section(title:'正在上映',items:d[1],onFavorite:widget.onFavorite),
        Section(title:'即将上映',items:d[2],onFavorite:widget.onFavorite),
        Section(title:'正在播出的剧集',items:d[3],onFavorite:widget.onFavorite),
      ]);
    }),
  ])));
}

class Search extends StatefulWidget {
  const Search({super.key,required this.api,required this.onFavorite});
  final Tmdb api; final Future<void> Function(Film) onFavorite;
  @override State<Search> createState()=>_SearchState();
}
class _SearchState extends State<Search>{
  final controller=TextEditingController(); List<Film> items=[]; bool busy=false; String? error;
  Future<void> run(String q)async{
    if(q.trim().isEmpty)return;setState(() { busy=true; error=null; });
    try{final found=await widget.api.search(q.trim());if(mounted)setState(()=>items=found);}
    catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>SafeArea(child:Column(children:[
    Padding(padding:const EdgeInsets.all(14),child:TextField(controller:controller,textInputAction:TextInputAction.search,onSubmitted:run,
      decoration:InputDecoration(hintText:'搜索电影、电视剧或关键词',prefixIcon:const Icon(Icons.search),suffixIcon:IconButton(onPressed:()=>run(controller.text),icon:const Icon(Icons.arrow_forward)),filled:true,fillColor:panel,border:OutlineInputBorder(borderRadius:BorderRadius.circular(14),borderSide:BorderSide.none)))),
    if(busy)const LinearProgressIndicator(color:gold),
    if(error!=null)Text(error!,style:const TextStyle(color:Colors.redAccent)),
    Expanded(child:items.isEmpty?Center(child:Text(widget.api.key.isEmpty?'请先配置 TMDB API Key':'搜索最新电影和电视剧',style:const TextStyle(color:Colors.white54))):GridView.builder(padding:const EdgeInsets.all(12),gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:3,childAspectRatio:.52,crossAxisSpacing:10,mainAxisSpacing:14),itemCount:items.length,itemBuilder:(c,i)=>Poster(film:items[i],onFavorite:widget.onFavorite))),
  ]));
}

class Favorites extends StatelessWidget{
  const Favorites({super.key,required this.items,required this.onFavorite});
  final List<Film> items;final Future<void> Function(Film) onFavorite;
  @override Widget build(BuildContext context)=>SafeArea(child:Column(children:[
    const Padding(padding:EdgeInsets.all(20),child:Align(alignment:Alignment.centerLeft,child:Text('我的收藏',style:TextStyle(fontSize:23,fontWeight:FontWeight.bold)))),
    Expanded(child:items.isEmpty?const Center(child:Text('还没有收藏影视',style:TextStyle(color:Colors.white54))):GridView.builder(padding:const EdgeInsets.all(12),gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:3,childAspectRatio:.52,crossAxisSpacing:10,mainAxisSpacing:14),itemCount:items.length,itemBuilder:(c,i)=>Poster(film:items[i],onFavorite:onFavorite))),
  ]));
}

class Settings extends StatefulWidget{
  const Settings({super.key,required this.keyValue,required this.region,required this.onSave});
  final String keyValue,region;final Future<void> Function(String,String) onSave;
  @override State<Settings> createState()=>_SettingsState();
}
class _SettingsState extends State<Settings>{
  late final controller=TextEditingController(text:widget.keyValue);late String region=widget.region;bool obscure=true;
  @override Widget build(BuildContext context)=>SafeArea(child:ListView(padding:const EdgeInsets.all(20),children:[
    const Text('设置',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
    const SizedBox(height:18),
    const Text('影视数据服务',style:TextStyle(fontSize:17,fontWeight:FontWeight.bold)),
    const SizedBox(height:8),
    const Text('TMDB 提供最新电影、电视剧、海报及官方观看渠道。填写自己的 TMDB v3 API Key；密钥只保存在本机。',style:TextStyle(color:Colors.white60,height:1.5)),
    const SizedBox(height:14),
    TextField(controller:controller,obscureText:obscure,decoration:InputDecoration(labelText:'TMDB API Key',filled:true,fillColor:panel,suffixIcon:IconButton(onPressed:()=>setState(()=>obscure=!obscure),icon:Icon(obscure?Icons.visibility:Icons.visibility_off)),border:OutlineInputBorder(borderRadius:BorderRadius.circular(12)))),
    const SizedBox(height:14),
    DropdownButtonFormField<String>(value:region,decoration:InputDecoration(labelText:'观看渠道地区',filled:true,fillColor:panel,border:OutlineInputBorder(borderRadius:BorderRadius.circular(12))),items:const[
      DropdownMenuItem(value:'JP',child:Text('日本')),DropdownMenuItem(value:'CN',child:Text('中国大陆')),DropdownMenuItem(value:'US',child:Text('美国')),DropdownMenuItem(value:'GB',child:Text('英国')),DropdownMenuItem(value:'HK',child:Text('中国香港')),DropdownMenuItem(value:'TW',child:Text('中国台湾')),
    ],onChanged:(v){if(v!=null)setState(()=>region=v);}),
    const SizedBox(height:18),
    FilledButton.icon(onPressed:()async{await widget.onSave(controller.text.trim(),region);if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('设置已保存')));},icon:const Icon(Icons.save),label:const Text('保存设置'),style:FilledButton.styleFrom(backgroundColor:gold,foregroundColor:Colors.black,padding:const EdgeInsets.all(14))),
    const SizedBox(height:24),const Divider(color:Colors.white12),
    const ListTile(leading:Icon(Icons.verified_user_outlined),title:Text('来源安全'),subtitle:Text('展示影视元数据及官方观看渠道，不抓取或转播未经授权的视频流。')),
    const ListTile(leading:Icon(Icons.high_quality_outlined),title:Text('高清播放'),subtitle:Text('清晰度取决于授权平台实际提供的播放能力，不虚标 4K。')),
  ]));
  @override void dispose(){controller.dispose();super.dispose();}
}

class SetupPrompt extends StatelessWidget{
  const SetupPrompt({super.key});
  @override Widget build(BuildContext context)=>Container(margin:const EdgeInsets.all(20),padding:const EdgeInsets.all(22),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(20)),child:const Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Icon(Icons.movie_filter,color:gold,size:42),SizedBox(height:14),Text('连接影视数据服务',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),SizedBox(height:8),
    Text('请打开「我的」页面配置 TMDB API Key，即可查看热门、正在上映、即将上映及最新剧集。',style:TextStyle(color:Colors.white60,height:1.5)),
  ]));
}

class HeroFilm extends StatelessWidget{
  const HeroFilm({super.key,required this.film,required this.onFavorite});
  final Film film;final Future<void> Function(Film) onFavorite;
  @override Widget build(BuildContext context)=>GestureDetector(onTap:()=>openFilm(context,film,onFavorite),child:Container(height:310,margin:const EdgeInsets.fromLTRB(16,8,16,18),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(20),image:film.backdropUrl.isEmpty?null:DecorationImage(image:CachedNetworkImageProvider(film.backdropUrl),fit:BoxFit.cover)),child:Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(borderRadius:BorderRadius.circular(20),gradient:const LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Colors.transparent,Color(0xEE070A12)])),child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisAlignment:MainAxisAlignment.end,children:[
    const Text('本周焦点',style:TextStyle(color:gold,fontWeight:FontWeight.bold)),const SizedBox(height:8),Text(film.title,style:const TextStyle(fontSize:25,fontWeight:FontWeight.w900)),const SizedBox(height:8),Text(film.year+' · ★ '+film.score.toStringAsFixed(1)),const SizedBox(height:12),const Text('查看详情与官方观看渠道'),
  ]))));
}

class Section extends StatelessWidget{
  const Section({super.key,required this.title,required this.items,required this.onFavorite});
  final String title;final List<Film> items;final Future<void> Function(Film) onFavorite;
  @override Widget build(BuildContext context){if(items.isEmpty)return const SizedBox.shrink();return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Padding(padding:const EdgeInsets.fromLTRB(18,12,18,10),child:Text(title,style:const TextStyle(fontSize:19,fontWeight:FontWeight.bold))),
    SizedBox(height:218,child:ListView.separated(padding:const EdgeInsets.symmetric(horizontal:16),scrollDirection:Axis.horizontal,itemCount:items.length,separatorBuilder:(_,__)=>const SizedBox(width:12),itemBuilder:(c,i)=>SizedBox(width:126,child:Poster(film:items[i],onFavorite:onFavorite)))),
  ]);}
}

class Poster extends StatelessWidget{
  const Poster({super.key,required this.film,required this.onFavorite});
  final Film film;final Future<void> Function(Film) onFavorite;
  @override Widget build(BuildContext context)=>GestureDetector(onTap:()=>openFilm(context,film,onFavorite),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Expanded(child:ClipRRect(borderRadius:BorderRadius.circular(12),child:film.posterUrl.isEmpty?Container(color:panel,child:const Icon(Icons.movie,color:Colors.white24,size:38)):CachedNetworkImage(imageUrl:film.posterUrl,fit:BoxFit.cover,width:130,errorWidget:(_,__,___)=>Container(color:panel,child:const Icon(Icons.broken_image))))),
    const SizedBox(height:7),Text(film.title,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w600)),
    Text(film.year+' · ★ '+film.score.toStringAsFixed(1),style:const TextStyle(color:Colors.white54,fontSize:11)),
  ]));
}

Future<void> openFilm(BuildContext context,Film film,Future<void> Function(Film) onFavorite)async{
  final p=await SharedPreferences.getInstance();final k=p.getString('tmdb_key')??'';final r=p.getString('region')??'JP';
  if(!context.mounted)return;
  Navigator.push(context,MaterialPageRoute(builder:(_)=>FilmDetail(film:film,api:Tmdb(k,r),onFavorite:onFavorite)));
}

class FilmDetail extends StatefulWidget{
  const FilmDetail({super.key,required this.film,required this.api,required this.onFavorite});
  final Film film;final Tmdb api;final Future<void> Function(Film) onFavorite;
  @override State<FilmDetail> createState()=>_FilmDetailState();
}
class _FilmDetailState extends State<FilmDetail>{
  late Future<List<Map<String,dynamic>>> future=widget.api.providers(widget.film);
  String label(String v)=>switch(v){'flatrate'=>'订阅观看','free'=>'免费','ads'=>'含广告','rent'=>'租赁','buy'=>'购买',_=>'观看'};
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('影视详情')),body:ListView(children:[
    if(widget.film.backdropUrl.isNotEmpty)CachedNetworkImage(imageUrl:widget.film.backdropUrl,height:210,fit:BoxFit.cover),
    Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(widget.film.title,style:const TextStyle(fontSize:25,fontWeight:FontWeight.w900)),
      const SizedBox(height:8),Text(widget.film.year+' · ★ '+widget.film.score.toStringAsFixed(1),style:const TextStyle(color:gold)),
      const SizedBox(height:14),Text(widget.film.overview.isEmpty?'暂无剧情简介。':widget.film.overview,style:const TextStyle(height:1.55,color:Colors.white70)),
      const SizedBox(height:18),OutlinedButton.icon(onPressed:()=>widget.onFavorite(widget.film),icon:const Icon(Icons.favorite_border),label:const Text('添加 / 移除收藏')),
      const SizedBox(height:18),const Text('官方观看渠道',style:TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
      Text('地区：'+widget.api.region+'。实际订阅及播放条件以平台为准。',style:const TextStyle(color:Colors.white54,fontSize:12)),
      const SizedBox(height:10),
      FutureBuilder<List<Map<String,dynamic>>>(future:future,builder:(c,s){
        if(s.hasError)return Text(s.error.toString(),style:const TextStyle(color:Colors.redAccent));
        if(!s.hasData)return const Center(child:CircularProgressIndicator(color:gold));
        if(s.data!.isEmpty)return const Text('当前地区暂无已登记的官方观看渠道。',style:TextStyle(color:Colors.white54));
        return Column(children:s.data!.map((p)=>Card(color:panel,child:ListTile(
          leading:p['logo_path']==null?const Icon(Icons.ondemand_video,color:gold):CachedNetworkImage(imageUrl:'https://image.tmdb.org/t/p/w92'+p['logo_path'].toString(),width:42,height:42),
          title:Text((p['provider_name']??'视频平台').toString()),subtitle:Text(label((p['availability']??'').toString())),trailing:const Icon(Icons.open_in_new),
          onTap:()=>launchUrl(Uri.https('www.themoviedb.org','/'+widget.film.type+'/'+widget.film.id.toString()+'/watch',{'locale':widget.api.region}),mode:LaunchMode.externalApplication),
        ))).toList());
      }),
      const SizedBox(height:18),const Text('本版本展示合法平台的可观看信息并跳转官方页面；尚未接入未经授权的第三方直播放流。',style:TextStyle(color:Colors.white38,fontSize:12,height:1.4)),
    ])),
  ]));
}
