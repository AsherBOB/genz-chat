import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../core/env.dart';

class GenesisWebScreen extends StatefulWidget {
  const GenesisWebScreen({super.key});

  @override
  State<GenesisWebScreen> createState() => _GenesisWebScreenState();
}

class _GenesisWebScreenState extends State<GenesisWebScreen> {
  late final WebViewController _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF070A12))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) => setState(() => _loading = true),
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
        ),
      )
      ..loadRequest(Uri.parse(Env.genesisWebUrl));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('GENESIS AI'),
        actions: [
          IconButton(
            tooltip: 'Refresh GENESIS AI',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() => _loading = true);
              _controller.reload();
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading)
            Container(
              color: const Color(0xFF070A12),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Color(0xFF38BDF8)),
                    SizedBox(height: 16),
                    Text(
                      'Waking GENESIS AI...',
                      style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 15),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
