import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class MaziiLookupButton extends StatelessWidget {
  const MaziiLookupButton({super.key, required this.query});

  final String query;

  Future<void> _open(BuildContext context, String term) async {
    final uri = Uri(
      scheme: 'https',
      host: 'mazii.net',
      pathSegments: ['vi-VN', 'search', 'word', 'javi', term],
    );
    FocusScope.of(context).unfocus();
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black26,
      builder: (_) => _MaziiLookupDialog(uri: uri),
    );
  }

  @override
  Widget build(BuildContext context) {
    final term = query.trim();
    return Tooltip(
      message: 'Tra từ này trên Mazii',
      child: TextButton.icon(
        onPressed: term.isEmpty ? null : () => _open(context, term),
        icon: const Icon(Icons.language_rounded, size: 16),
        label: const Text('Mazii'),
      ),
    );
  }
}

class _MaziiLookupDialog extends StatefulWidget {
  const _MaziiLookupDialog({required this.uri});

  final Uri uri;

  @override
  State<_MaziiLookupDialog> createState() => _MaziiLookupDialogState();
}

class _MaziiLookupDialogState extends State<_MaziiLookupDialog> {
  WebViewController? _controller;
  Uri? _pageUri;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (WebViewPlatform.instance == null) return;
    _controller = WebViewController();
    unawaited(_load());
  }

  Future<void> _load() async {
    final controller = _controller!;
    setState(() {
      _pageUri = widget.uri;
      _loading = true;
      _failed = false;
    });
    try {
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      if (!mounted) return;
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (!request.isMainFrame) return NavigationDecision.navigate;
            final uri = Uri.tryParse(request.url);
            return uri?.scheme == 'https' &&
                    (uri?.host == 'mazii.net' || uri?.host == 'www.mazii.net')
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onPageStarted: (url) {
            if (mounted) {
              setState(() {
                _pageUri = Uri.tryParse(url);
                _loading = true;
              });
            }
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame != false) _showLoadError();
          },
          onHttpError: (error) {
            final uri = error.request?.uri ?? error.response?.uri;
            if (uri != null && uri == _pageUri) _showLoadError();
          },
        ),
      );
      if (mounted) await controller.loadRequest(widget.uri);
    } catch (_) {
      _showLoadError();
    }
  }

  void _showLoadError() {
    if (!mounted) return;
    setState(() {
      _failed = true;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Dialog(
      alignment: Alignment.centerRight,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 500,
        height: 550,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Mazii',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: 'Đóng Mazii',
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: controller == null
                  ? const Center(
                      child: Text(
                        'Thiết bị này chưa hỗ trợ mở Mazii trong ứng dụng.',
                      ),
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        WebViewWidget(controller: controller),
                        if (_loading && !_failed)
                          const Align(
                            alignment: Alignment.topCenter,
                            child: LinearProgressIndicator(minHeight: 2),
                          ),
                        if (_failed)
                          ColoredBox(
                            color: Theme.of(context).colorScheme.surface,
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('Không tải được kết quả Mazii.'),
                                  TextButton(
                                    onPressed: _load,
                                    child: const Text('Tải lại'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
