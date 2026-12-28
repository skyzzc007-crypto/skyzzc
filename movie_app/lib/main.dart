import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';

void main() => runApp(const MovieApp());

class MovieApp extends StatelessWidget {
  const MovieApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '4K影视中心', debugShowCheckedModeBanner: false,
    theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: const Color(0xFF090D16), colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00C8A0), brightness: Brightness.dark), useMaterial3: true),
    home: const HomePage(),
  );
}

class Film {
  final String id, title, year, description, license;
  const Film(this.id, this.title, this.year, this.description, this.license);
  String get posterUrl => 'https://archive.org/services/img/${Uri.encodeComponent(id)}';
  factory Film.fromJson(Map<String,dynamic> j) => Film(
    (j['identifier'] ?? '').toString(), (j['title'] ?? j['identifier'] ?? '未命名影片').toString(),
    (j['year'] ?? '').toString(), (j['description'] ?? '').toString(),
    (j['licenseurl'] ?? j['rights'] ?? '').toString());
}
class StreamSource { final String url, name; const StreamSource(this.url,this.name); }

class ArchiveApi {
  static const host = 'https://archive.org';

  Future<List<Film>> search(String term) async {
    final cleaned = term.trim();
    final safeTerm = cleaned.replaceAll('"', ' ').trim();
    final queries = <String>[
      if (cleaned.isEmpty) 'mediatype:movies'
      else 'mediatype:movies AND (title:("$safeTerm") OR description:("$safeTerm"))',
      if (cleaned.isEmpty) 'collection:prelinger AND mediatype:movies'
      else 'collection:prelinger AND mediatype:movies AND (title:("$safeTerm") OR description:("$safeTerm"))',
    ];
    final byId = <String, Film>{};
    Object? lastError;
    for (final q in queries) {
      try {
        final uri = Uri.https('archive.org', '/advancedsearch.php', {
          'q': q, 'fl[]': 'identifier,title,year,description,licenseurl,rights',
          'rows': '60', 'page': '1', 'output': 'json', 'sort[]': 'downloads desc',
        });
        final response = await http.get(uri, headers: {'User-Agent': '4KMovieHub/1.1'})
            .timeout(const Duration(seconds: 25));
        if (response.statusCode != 200) throw Exception('影视目录暂时无法访问（HTTP ${response.statusCode}）');
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final docs = (decoded['response'] as Map<String, dynamic>?)?['docs'] as List? ?? const [];
        for (final raw in docs) {
          if (raw is! Map<String, dynamic>) continue;
          final film = Film.fromJson(raw);
          if (film.id.isNotEmpty) byId.putIfAbsent(film.id, () => film);
        }
        if (byId.length >= 30) break;
      } catch (e) { lastError = e; }
    }
    if (byId.isEmpty && lastError != null) throw Exception('暂时无法连接影视目录，请检查网络后重试。');
    return byId.values.toList();
  }

  Future<List<StreamSource>> sources(String id) async {
    final r = await http.get(Uri.parse('$host/metadata/${Uri.encodeComponent(id)}'))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) {
      throw Exception('无法读取影片文件信息');
    }
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    final found = <StreamSource>[];
    for (final raw in (data['files'] as List? ?? [])) {
      final f = raw as Map<String, dynamic>;
      final name = (f['name'] ?? '').toString();
      final fmt = (f['format'] ?? '').toString().toLowerCase();
      final n = name.toLowerCase();
      if ((n.endsWith('.mp4') || n.endsWith('.m4v')) &&
          !n.contains('sample') &&
          !n.contains('thumb') &&
          (fmt.contains('mpeg4') || fmt.contains('h.264') || fmt == 'unknown' || fmt.isEmpty)) {
        found.add(StreamSource('$host/download/${Uri.encodeComponent(id)}/${Uri.encodeComponent(name)}', name));
      }
    }
    found.sort((a, b) => a.name.length.compareTo(b.name.length));
    return found.take(8).toList();
  }
}

Widget _posterFallback({double iconSize = 48}) => Container(
  color: const Color(0xFF202D40),
  alignment: Alignment.center,
  child: Icon(Icons.local_movies_outlined, size: iconSize, color: const Color(0xFF62DCC1)),
);

class ArchivePoster extends StatelessWidget {
  final Film film;
  final double? height;
  const ArchivePoster({super.key, required this.film, this.height});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: height,
    child: Image.network(
      film.posterUrl,
      fit: BoxFit.cover,
      headers: const {'Accept': 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8'},
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : _posterFallback(),
      errorBuilder: (context, error, stack) => _posterFallback(),
    ),
  );
}

class HomePage extends StatefulWidget { const HomePage({super.key}); @override State<HomePage> createState()=>_HomePageState(); }
class _HomePageState extends State<HomePage> {
  final api=ArchiveApi(), searchBox=TextEditingController();
  List<Film> films=[]; bool loading=false; String? error; String category='精选';
  @override void initState(){super.initState();_search('');}
  @override void dispose(){searchBox.dispose();super.dispose();}
  Future<void> _search(String q) async {
    setState(() { loading=true; error=null; });
    try { final items=await api.search(q); if (!mounted) { return; } setState(() { films=items; loading=false; error=items.isEmpty?'没有找到带明确开放许可标识的影片。可试试英文片名。':null; }); }
    catch(e){if (!mounted) { return; }setState(() { loading=false; error=e.toString().replaceFirst('Exception: ',''); });}
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Row(children:[Icon(Icons.movie_filter,color:Color(0xFF00D6A5)),SizedBox(width:9),Text('4K影视中心',style:TextStyle(fontWeight:FontWeight.w800))]),actions:[
      IconButton(tooltip:'全网网页搜索',onPressed:() async { final q=searchBox.text.trim(); if(q.isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('请先输入影片名称')));return;} final uri=Uri.https('www.google.com','/search',{'q':'电影 $q 在线观看 官方 免费'}); await launchUrl(uri,mode:LaunchMode.externalApplication); },icon:const Icon(Icons.travel_explore)),
      IconButton(onPressed:()=>_search(searchBox.text),icon:const Icon(Icons.refresh))
    ]),
    body:SafeArea(child:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(16,8,16,12),child:Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF123D43),Color(0xFF18263B)]),borderRadius:BorderRadius.circular(20)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('全网影视发现',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold)),
        const SizedBox(height:5),const Text('扩大搜索范围；播放能力按来源与权限状态判断',style:TextStyle(color:Colors.white70)),const SizedBox(height:14),
        TextField(controller:searchBox,textInputAction:TextInputAction.search,onSubmitted:_search,decoration:InputDecoration(hintText:'搜索中英文片名或关键词',prefixIcon:const Icon(Icons.search),suffixIcon:IconButton(onPressed:()=>_search(searchBox.text),icon:const Icon(Icons.arrow_forward)),filled:true,fillColor:const Color(0xFF0B1420),border:OutlineInputBorder(borderRadius:BorderRadius.circular(14),borderSide:BorderSide.none))),
      ]))),
      SizedBox(height:42,child:ListView(scrollDirection:Axis.horizontal,padding:const EdgeInsets.symmetric(horizontal:16),children:[
        for(final c in ['精选','电影','纪录片','动画']) Padding(padding:const EdgeInsets.only(right:8),child:ChoiceChip(label:Text(c),selected:category==c,onSelected:(_){setState(()=>category=c);_search(c=='精选'?'':c=='电影'?'film':c=='纪录片'?'documentary':'animation');})),
      ])),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('主流平台官方搜索', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white70)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [
            _platformSearchChip(context, '优酷', 'https://so.youku.com/search_video/q_'),
            _platformSearchChip(context, '腾讯视频', 'https://v.qq.com/x/search/?q='),
            _platformSearchChip(context, '爱奇艺', 'https://so.iqiyi.com/so/q_'),
            _platformSearchChip(context, '哔哩哔哩', 'https://search.bilibili.com/all?keyword='),
          ]),
          const SizedBox(height: 4),
          const Text('点击后在官方平台页面搜索；是否免费及可用画质以平台页面实际标注为准。',
            style: TextStyle(fontSize: 10, color: Colors.white54)),
        ]),
      ),
      const SizedBox(height:8),
      Expanded(child:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Padding(padding:const EdgeInsets.all(28),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.cloud_off,size:42,color:Colors.white54),const SizedBox(height:12),Text(error!,textAlign:TextAlign.center),const SizedBox(height:12),FilledButton(onPressed:()=>_search(searchBox.text),child:const Text('重试'))]))):GridView.builder(
        padding:const EdgeInsets.fromLTRB(16,8,16,24),itemCount:films.length,gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,childAspectRatio:.72,crossAxisSpacing:12,mainAxisSpacing:12),
        itemBuilder:(context,i)=>FilmTile(film:films[i],onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>DetailPage(film:films[i],api:api)))),
      )),
    ])),
    bottomNavigationBar:const SafeArea(child:Padding(padding:EdgeInsets.all(10),child:Text('目录：Internet Archive。搜索结果可能缺少版权信息；仅对可确认开放许可的文件提供应用内播放。4K 取决于原始文件与设备能力。',textAlign:TextAlign.center,style:TextStyle(fontSize:10,color:Colors.white54)))),
  );
}


Widget _platformSearchChip(BuildContext context, String name, String baseUrl) {
  return ActionChip(
    label: Text(name),
    avatar: const Icon(Icons.open_in_new, size: 14),
    onPressed: () async {
      final state = context.findAncestorStateOfType<_HomePageState>();
      final keyword = state?.searchBox.text.trim() ?? '';
      if (keyword.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('请先输入电影名称或关键词')),
        );
        return;
      }
      final uri = Uri.parse('$baseUrl${Uri.encodeComponent(keyword)}');
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('暂时无法打开$name，请检查网络')),
        );
      }
    },
  );
}

class FilmTile extends StatelessWidget {
  final Film film; final VoidCallback onTap;
  const FilmTile({super.key,required this.film,required this.onTap});
  @override Widget build(BuildContext context)=>InkWell(onTap:onTap,borderRadius:BorderRadius.circular(16),child:Card(color:const Color(0xFF151D2B),clipBehavior:Clip.antiAlias,child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Expanded(child:ClipRRect(borderRadius:BorderRadius.circular(12),child:ArchivePoster(film:film))),
    const SizedBox(height:10),Text(film.title,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.bold)),
    const SizedBox(height:4),Text(film.year.isEmpty?'开放许可资源':film.year,style:const TextStyle(color:Colors.white60,fontSize:12)),
    const SizedBox(height:5),Row(children:[Icon(_isOpenLicense(film.license)?Icons.verified_outlined:Icons.info_outline,size:14,color:_isOpenLicense(film.license)?const Color(0xFF00D6A5):Colors.orangeAccent),const SizedBox(width:4),Text(film.license.isEmpty?'许可信息未注明':(_isOpenLicense(film.license)?'开放许可标记':'需核实播放权限'),style:const TextStyle(fontSize:11,color:Colors.white70))]),
  ]))));
}

bool _isOpenLicense(String value) { final v=value.toLowerCase(); return v.contains('creativecommons.org') || v.contains('publicdomain') || v.contains('public domain'); }

class DetailPage extends StatefulWidget { final Film film; final ArchiveApi api; const DetailPage({super.key,required this.film,required this.api}); @override State<DetailPage> createState()=>_DetailPageState(); }
class _DetailPageState extends State<DetailPage> {
  List<StreamSource> sources=[]; bool loading=true; String? error;
  @override void initState(){super.initState();_load();}
  Future<void> _load() async {try{final s=await widget.api.sources(widget.film.id);if (!mounted) { return; }setState(() { sources=s; loading=false; error=s.isEmpty?'没有找到可直接播放的 MP4 文件。':null; });}catch(e){if (!mounted) { return; }setState(() { loading=false; error=e.toString(); });}}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('影片详情')),body:ListView(padding:const EdgeInsets.all(18),children:[
    ClipRRect(borderRadius:BorderRadius.circular(18),child:ArchivePoster(film:widget.film,height:180)),
    const SizedBox(height:18),Text(widget.film.title,style:const TextStyle(fontSize:23,fontWeight:FontWeight.bold)),const SizedBox(height:8),Text(widget.film.year,style:const TextStyle(color:Colors.white60)),
    const SizedBox(height:14),Text(widget.film.description.isEmpty?'暂无简介。':widget.film.description,maxLines:8,overflow:TextOverflow.ellipsis),
    const SizedBox(height:18),const Text('可播放资源',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),const SizedBox(height:8),
    if (!_isOpenLicense(widget.film.license)) Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.orange.withValues(alpha: .10), borderRadius: BorderRadius.circular(12)),
      child: const Text('该条目的许可信息不足以确认可在应用内播放。你可以查看原始来源页面及其使用条款。', style: TextStyle(color: Colors.orangeAccent)),
    ),
    if (!_isOpenLicense(widget.film.license)) OutlinedButton.icon(
      onPressed: () => launchUrl(Uri.parse('https://archive.org/details/${Uri.encodeComponent(widget.film.id)}'), mode: LaunchMode.externalApplication),
      icon: const Icon(Icons.open_in_new), label: const Text('打开原始资源页面'),
    ),
    if(loading && _isOpenLicense(widget.film.license))const Center(child:Padding(padding:EdgeInsets.all(24),child:CircularProgressIndicator())),
    if(error!=null && _isOpenLicense(widget.film.license))Text(error!,style:const TextStyle(color:Colors.orangeAccent)),
    if(_isOpenLicense(widget.film.license)) for(final s in sources)Card(color:const Color(0xFF151D2B),child:ListTile(leading:const Icon(Icons.play_circle_fill,color:Color(0xFF00D6A5)),title:Text(s.name,maxLines:1,overflow:TextOverflow.ellipsis),subtitle:const Text('原始文件画质；不会虚假放大为 4K'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>PlayerPage(source:s))))),
    const SizedBox(height:14),Text('许可信息：${widget.film.license.isEmpty?'未提供':widget.film.license}',style:const TextStyle(fontSize:11,color:Colors.white54)),
    const SizedBox(height:8),Text('资源编号：${widget.film.id}',style:const TextStyle(fontSize:11,color:Colors.white38)),
  ]));
}

class PlayerPage extends StatefulWidget {
  final StreamSource source;
  const PlayerPage({super.key, required this.source});
  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  VideoPlayerController? player;
  String? error;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final controller = VideoPlayerController.networkUrl(Uri.parse(widget.source.url));
    player = controller;
    try {
      await controller.initialize().timeout(const Duration(seconds: 35));
      if (!mounted) { return; }
      setState(() => ready = true);
      await controller.play();
    } catch (exception) {
      if (!mounted) { return; }
      setState(() => error = '播放失败：$exception');
    }
  }

  @override
  void dispose() {
    player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = player;
    Widget content;
    if (error != null) {
      content = Text(error!, textAlign: TextAlign.center);
    } else if (!ready || controller == null) {
      content = const CircularProgressIndicator();
    } else {
      content = AspectRatio(
        aspectRatio: controller.value.aspectRatio,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            VideoPlayer(controller),
            VideoProgressIndicator(
              controller,
              allowScrubbing: true,
              padding: const EdgeInsets.all(12),
            ),
            Center(
              child: IconButton.filledTonal(
                iconSize: 42,
                icon: Icon(controller.value.isPlaying ? Icons.pause : Icons.play_arrow),
                onPressed: () {
                  setState(() {
                    if (controller.value.isPlaying) {
                      controller.pause();
                    } else {
                      controller.play();
                    }
                  });
                },
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('在线播放')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: content,
        ),
      ),
    );
  }
}