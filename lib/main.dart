import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sing_box/sing_box.dart';

import 'public_proxy_discovery.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Render Flutter UI immediately. Native VPN/plugin startup must not block
  // runApp(), otherwise a slow platform-channel initialization leaves users
  // staring at the Android launch screen with no visible interface.
  runApp(const FreeRouteApp());
}

class FreeRouteApp extends StatelessWidget {
  const FreeRouteApp({super.key, this.initError});
  final Object? initError;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'FreeRoute 免费代理',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B5B)),
          useMaterial3: true,
        ),
        home: HomePage(initError: initError),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.initError});
  final Object? initError;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _config = TextEditingController();
  StreamSubscription<SingBoxConnectionStatus>? _statusSub;
  StreamSubscription<SingBoxConnectionState>? _stateSub;
  StreamSubscription<SingBoxConnectionStats>? _statsSub;
  SingBoxConnectionStatus? _status;
  SingBoxConnectionStats? _stats;
  List<SingBoxServerConfig> _servers = [];
  final Map<String, SingBoxPingResult> _pings = {};
  Object? _error;
  bool _busy = false;
  bool _ready = false;
  String _version = '读取中…';
  String? _speedSummary;
  SingBoxRoutingMode _routingMode = SingBoxRoutingMode.proxyAll;
  final _proxyDomains = TextEditingController(
    text: 'google.com, youtube.com, youtu.be, x.com, twitter.com, facebook.com, instagram.com, telegram.org, t.me, github.com, reddit.com, wikipedia.org',
  );

  Future<void> _applyRoutingRules() async {
    final domains = _proxyDomains.text
        .split(RegExp(r'[，,\s]+'))
        .map((value) => value.trim().toLowerCase())
        .where((value) => value.isNotEmpty)
        .map((value) => value.replaceFirst(RegExp(r'^\*\.'), ''))
        .toSet()
        .toList();
    await SingBox.instance.updateRoutingRules(
      (rules) => rules.copyWith(
        mode: _routingMode,
        proxyDomains: domains,
      ),
    );
  }

  bool get _connected => _status == SingBoxConnectionStatus.connected;
  bool get _transitioning => _status?.isTransitioning ?? false;

  String get _statusText {
    if (!_ready) return '正在初始化 VPN 核心…';
    switch (_status?.name) {
      case 'connected':
        return '已连接';
      case 'connecting':
        return '正在连接…';
      case 'disconnecting':
        return '正在断开…';
      case 'disconnected':
        return '未连接';
      case null:
        return '状态未知';
      default:
        return '状态未知';
    }
  }

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    if (widget.initError != null) {
      setState(() => _error = widget.initError);
      return;
    }
    try {
      await SingBox.instance.initialize(
        const SingBoxOptions(
          android: SingBoxAndroidOptions(
            notificationTitle: 'FreeRoute VPN',
            stopActionTitle: '断开连接',
          ),
        ),
      ).timeout(const Duration(seconds: 25));
      final savedRouting = jsonDecode(
        await SingBox.instance.exportRoutingRules(),
      ) as Map<String, dynamic>;
      final savedMode = savedRouting['mode']?.toString();
      final savedDomains =
          savedRouting['proxyDomains'] ?? savedRouting['proxy_domains'];
      if (savedMode != null) {
        _routingMode = SingBoxRoutingMode.values.firstWhere(
          (mode) => mode.name == savedMode,
          orElse: () => SingBoxRoutingMode.proxyAll,
        );
      }
      if (savedDomains is List) {
        _proxyDomains.text = savedDomains.join(', ');
      }
      if (!mounted) return;
      _statusSub = SingBox.instance.watchConnectionStatus().listen((value) {
        if (mounted) setState(() => _status = value);
      }, onError: (Object error) {
        if (mounted) setState(() => _error = error);
      });
      _stateSub = SingBox.instance.watchConnectionState().listen((value) {
        if (mounted && value.error != null && value.error!.isNotEmpty) {
          setState(() => _error = value.error);
        }
      });
      _statsSub = SingBox.instance.watchConnectionStats().listen((value) {
        if (mounted) setState(() => _stats = value);
      });
      final version = await SingBox.instance.getSingBoxVersion();
      if (!mounted) return;
      setState(() {
        _version = version;
        _status = SingBox.instance.status;
        _ready = true;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _connect() async {
    final input = _config.text.trim();
    if (input.isEmpty) {
      setState(() => _error = '请先粘贴你有权使用的节点链接、订阅地址或 sing-box JSON。');
      return;
    }
    await _run(() async {
      await _applyRoutingRules();
      if (input.startsWith('{')) {
        await SingBox.instance.connect(input);
        return;
      }
      List<SingBoxServerConfig> servers;
      if (input.startsWith('https://')) {
        final sub = await SingBox.instance.addSubscription(
          input,
          name: '导入订阅',
          autoUpdate: true,
        );
        servers = (await SingBox.instance.getServerConfigs())
            .where((server) => server.subscriptionId == sub.id)
            .toList();
      } else {
        servers = await SingBox.instance.importServerConfigs(input);
      }
      if (servers.isEmpty) throw const FormatException('未识别到有效节点。');
      await _testAndConnect(servers);
    });
  }

  Future<void> _discover() async {
    await _run(() async {
      await _applyRoutingRules();
      final outbounds = await PublicProxyDiscovery.fetchOutbounds();
      final servers = await SingBox.instance.importServerConfigs(jsonEncode(outbounds));
      if (servers.isEmpty) throw const FormatException('公开列表没有可导入的节点。');
      await _testAndConnect(servers);
    });
  }

  Future<void> _testAndConnect(List<SingBoxServerConfig> servers) async {
    if (!mounted) return;
    setState(() {
      _servers = servers;
      _pings.clear();
    });
    await for (final ping in SingBox.instance.pingServers(
      servers,
      concurrency: 8,
      timeout: const Duration(seconds: 6),
    )) {
      if (!mounted) return;
      final id = ping.serverId;
      if (id != null) setState(() => _pings[id] = ping);
    }
    final responsive = servers.where((server) {
      final ping = _pings[server.id];
      return ping != null && ping.success;
    }).toList();
    if (responsive.isEmpty) throw const FormatException('没有节点通过连通性测速。');
    await SingBox.instance.connectToServers(responsive);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on SingBoxPermissionException {
      if (mounted) setState(() => _error = '未授予 Android VPN 权限。');
    } on SingBoxConfigException catch (error) {
      if (mounted) setState(() => _error = '配置错误：${error.message}');
    } on SingBoxStartException catch (error) {
      if (mounted) setState(() => _error = 'VPN 启动失败：${error.message}');
    } on SingBoxTimeoutException catch (error) {
      if (mounted) setState(() => _error = '连接超时：${error.message}');
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnect() => _run(() => SingBox.instance.disconnect());

  Future<void> _testCurrentSpeed() => _run(() async {
        final result = await SingBox.instance.testSpeed();
        if (!mounted) return;
        setState(() => _speedSummary =
            '下载 ${result.downloadMbps.toStringAsFixed(1)} Mbps · 上传 ${result.uploadMbps.toStringAsFixed(1)} Mbps');
      });

  String _rate(num? bytes) {
    final value = (bytes ?? 0).toDouble();
    if (value >= 1048576) return '${(value / 1048576).toStringAsFixed(1)} MB/s';
    if (value >= 1024) return '${(value / 1024).toStringAsFixed(1)} KB/s';
    return '${value.toStringAsFixed(0)} B/s';
  }

  @override
  void dispose() {
    _statusSub?.cancel();
    _stateSub?.cancel();
    _statsSub?.cancel();
    _config.dispose();
    _proxyDomains.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = _connected;
    return Scaffold(
      appBar: AppBar(title: const Text('FreeRoute 免费代理')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(active ? Icons.shield : Icons.shield_outlined,
                        size: 54, color: active ? Colors.green : null),
                    const SizedBox(height: 8),
                    Text(active ? 'VPN 运行中' : 'VPN 未连接',
                        style: Theme.of(context).textTheme.headlineSmall),
                    Text(_statusText),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: !_ready || _busy || _transitioning
                            ? null
                            : (active ? _disconnect : _connect),
                        icon: Icon(active ? Icons.link_off : Icons.vpn_key),
                        label: Text(_busy ? '请稍候…' : (active ? '断开 VPN' : '测速并连接')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: !_ready || _busy || _transitioning || active ? null : _discover,
              icon: const Icon(Icons.travel_explore),
              label: const Text('自动搜寻免费公开节点并测速连接'),
            ),
            if (active) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : _testCurrentSpeed,
                icon: const Icon(Icons.speed),
                label: Text(_busy ? '测速中…' : '测试当前线路实际网速'),
              ),
              if (_speedSummary != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(_speedSummary!, textAlign: TextAlign.center),
                ),
            ],
            const SizedBox(height: 18),
            Text('路由模式', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RadioListTile<SingBoxRoutingMode>(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('全局路由'),
                      subtitle: const Text('所有网站和应用流量都经过代理节点。'),
                      value: SingBoxRoutingMode.proxyAll,
                      groupValue: _routingMode,
                      onChanged: active || _busy
                          ? null
                          : (value) => setState(() => _routingMode = value!),
                    ),
                    RadioListTile<SingBoxRoutingMode>(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('智能路由'),
                      subtitle: const Text('规则列表中的网站走代理，其余网站直接连接。'),
                      value: SingBoxRoutingMode.proxyListed,
                      groupValue: _routingMode,
                      onChanged: active || _busy
                          ? null
                          : (value) => setState(() => _routingMode = value!),
                    ),
                    if (_routingMode == SingBoxRoutingMode.proxyListed) ...[
                      const Divider(),
                      const Text('需要走代理的网站域名'),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _proxyDomains,
                        minLines: 2,
                        maxLines: 5,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          hintText: '例如：youtube.com, google.com',
                          helperText: '多个域名用逗号或空格分隔；未列出的网站默认直连。',
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: !_ready || _busy || active
                            ? null
                            : () => _run(_applyRoutingRules),
                        icon: const Icon(Icons.save_outlined),
                        label: const Text('保存路由设置'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text('导入节点配置', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text('粘贴你有权使用的节点分享链接（每行一个）、Base64 订阅内容、HTTPS 订阅地址或完整 sing-box JSON。'),
            const SizedBox(height: 10),
            TextField(
              controller: _config,
              minLines: 6,
              maxLines: 12,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.multiline,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'vless://…\nss://…\nHTTPS 订阅地址\n或 sing-box JSON',
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: active || _busy ? null : () async {
                  final clip = await Clipboard.getData(Clipboard.kTextPlain);
                  if (mounted && clip?.text != null) {
                    setState(() => _config.text = clip!.text!);
                  }
                },
                icon: const Icon(Icons.content_paste),
                label: const Text('从剪贴板粘贴'),
              ),
            ),
            if (_servers.isNotEmpty) ...[
              Text('测速结果（${_servers.length}）',
                  style: Theme.of(context).textTheme.titleMedium),
              ..._servers.map((server) {
                final ping = _pings[server.id];
                return ListTile(
                  dense: true,
                  title: Text(server.name),
                  subtitle: Text('${server.protocol} · ${server.server}:${server.port}'),
                  trailing: Text(ping == null ? '测速中…' : (ping.success ? '${ping.ping} ms' : '不可用')),
                );
              }),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text('错误：$_error',
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            Text('代理核心版本：$_version'),
            if (active && _stats != null)
              ListTile(
                leading: const Icon(Icons.download),
                title: Text('下载 ${_rate(_stats!.downloadSpeed)}'),
                subtitle: Text('上传 ${_rate(_stats!.uploadSpeed)}'),
              ),
            const SizedBox(height: 12),
            const Text(
              '安全提示：免费公开代理由第三方运营，可能记录或篡改流量。测速成功不代表可信，请勿通过公开代理登录账号、支付或传输敏感信息。FreeRoute 不提供免费服务器。',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
