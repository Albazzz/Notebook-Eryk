import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

Future<void> showMaziiLookup(
  BuildContext context,
  Iterable<String> queries, {
  Widget? belowDictionary,
}) async {
  final terms = queries.map((query) => query.trim()).where((query) => query.isNotEmpty).toSet().toList();
  if (terms.isEmpty) return;
  FocusScope.of(context).unfocus();
  await showDialog<void>(
    context: context,
    barrierColor: Colors.black26,
    builder: (_) => _MaziiLookupDialog(
      terms: terms,
      belowDictionary: belowDictionary,
    ),
  );
}

class MaziiSearchField extends StatelessWidget {
  const MaziiSearchField({
    super.key,
    required this.controller,
    required this.onSearch,
    this.focusNode,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSearch;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    focusNode: focusNode,
    textInputAction: TextInputAction.search,
    onSubmitted: (value) {
      final query = value.trim();
      if (query.isNotEmpty) onSearch(query);
    },
    decoration: InputDecoration(
      hintText: 'Ví dụ: 食べる, たべる, ăn...',
      suffixIcon: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          final query = value.text.trim();
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (value.text.isNotEmpty)
                IconButton(
                  tooltip: 'Xóa từ khóa',
                  icon: const Icon(Icons.clear_rounded),
                  onPressed: () {
                    controller.clear();
                    focusNode?.requestFocus();
                  },
                ),
              IconButton(
                tooltip: 'Tra trên Mazii',
                icon: const Icon(Icons.search_rounded),
                onPressed: query.isEmpty ? null : () => onSearch(query),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _MaziiLookupDialog extends StatefulWidget {
  const _MaziiLookupDialog({required this.terms, this.belowDictionary});

  final List<String> terms;
  final Widget? belowDictionary;

  @override
  State<_MaziiLookupDialog> createState() => _MaziiLookupDialogState();
}

class _MaziiLookupDialogState extends State<_MaziiLookupDialog> {
  late String _query = widget.terms.first;

  @override
  Widget build(BuildContext context) => Dialog(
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
                  child: Text('Mazii', style: Theme.of(context).textTheme.titleMedium),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: 'Đóng Mazii',
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          if (widget.terms.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: DropdownButton<String>(
                isExpanded: true,
                value: _query,
                items: [
                  for (final term in widget.terms)
                    DropdownMenuItem(value: term, child: Text(term, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _query = value);
                },
              ),
            ),
          const Divider(height: 1),
          Expanded(child: MaziiLookupView(key: ValueKey(_query), query: _query)),
          ?widget.belowDictionary,
        ],
      ),
    ),
  );
}

class MaziiLookupView extends StatefulWidget {
  const MaziiLookupView({super.key, required this.query});

  final String query;

  @override
  State<MaziiLookupView> createState() => _MaziiLookupViewState();
}

class _MaziiLookupViewState extends State<MaziiLookupView> {
  late final _uri = Uri(
    scheme: 'https',
    host: 'mazii.net',
    pathSegments: ['vi-VN', 'search', 'word', 'javi', widget.query],
  );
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
      _pageUri = _uri;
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
      if (mounted) await controller.loadRequest(_uri);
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
    if (controller == null) {
      return const Center(child: Text('Thiết bị này chưa hỗ trợ mở Mazii trong ứng dụng.'));
    }
    return Stack(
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
                  TextButton(onPressed: _load, child: const Text('Tải lại')),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
