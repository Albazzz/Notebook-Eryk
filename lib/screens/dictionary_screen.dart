import 'package:flutter/material.dart';

import '../models.dart';
import '../services.dart';
import '../widgets/common.dart';
import '../widgets/mazii_lookup.dart';

class DictionaryScreen extends StatefulWidget {
  const DictionaryScreen({super.key, required this.dictionary});

  final DictionaryRepository dictionary;

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends State<DictionaryScreen> {
  final _searchController = TextEditingController();
  Future<DictionaryEntry?>? _offlineResult;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(28),
    children: [
      const PageHeader(
        title: 'Tra từ nhanh',
        subtitle: 'Tra từ Nhật–Việt trên Mazii.',
      ),
      const SizedBox(height: 20),
      MaziiSearchField(
        controller: _searchController,
        onSearch: (query) => showMaziiLookup(context, [query]),
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: _searchController,
          builder: (context, value, _) => OutlinedButton.icon(
            icon: const Icon(Icons.menu_book_outlined),
            label: const Text('Tra ngoại tuyến'),
            onPressed: value.text.trim().isEmpty
                ? null
                : () {
                    FocusScope.of(context).unfocus();
                    setState(() {
                      _offlineResult = widget.dictionary.lookupNormalized(
                        value.text,
                      );
                    });
                  },
          ),
        ),
      ),
      if (_offlineResult != null)
        FutureBuilder<DictionaryEntry?>(
          future: _offlineResult,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) {
              return const Text('Không mở được từ điển ngoại tuyến');
            }
            final entry = snapshot.data;
            if (entry == null) return const Text('Không tìm thấy từ');
            return Card(
              child: ListTile(
                title: Text(entry.word),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (entry.reading.isNotEmpty) Text(entry.reading),
                    if (entry.hanViet.isNotEmpty) Text(entry.hanViet),
                    Text(entry.meaning),
                  ],
                ),
              ),
            );
          },
        ),
    ],
  );
}
