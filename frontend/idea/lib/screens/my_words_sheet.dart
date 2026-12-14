import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/api_service.dart';

/// 카테고리에 본인만 쓰는 단어를 추가하고 지우는 화면.
class MyWordsSheet extends StatefulWidget {
  final CategoryItem category;

  /// 지금 화면에 뽑혀 있는 단어. 지우면 이어서 쓸 수 없으므로 삭제를 막는다.
  final Set<String> inUse;

  const MyWordsSheet({super.key, required this.category, this.inUse = const {}});

  @override
  State<MyWordsSheet> createState() => _MyWordsSheetState();
}

class _MyWordsSheetState extends State<MyWordsSheet> {
  final _api = ApiService();
  final _ctrl = TextEditingController();
  List<WordItem>? _words;
  String? _loadError;
  String? _error;
  bool _busy = false;

  bool get _fromServer => !widget.category.id.startsWith('fallback_');

  @override
  void initState() {
    super.initState();
    if (_api.isLoggedIn && _fromServer) _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final words = await _api.getMyWords(widget.category.id);
      if (mounted) setState(() => _words = words);
    } catch (e) {
      if (mounted) setState(() => _loadError = '내 단어 목록을 불러오지 못했어요. 추가는 할 수 있어요.\n$e');
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _add() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    await _run(() async {
      final word = await _api.addMyWord(widget.category.id, text);
      if (mounted) _ctrl.clear();
      _words == null ? await _load() : _words = [..._words!, word];
    });
  }

  Future<void> _delete(WordItem word) => _run(() async {
        await _api.deleteMyWord(word.id);
        _words = _words!.where((w) => w.id != word.id).toList();
      });

  Widget _message(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Text(text, textAlign: TextAlign.center),
      );

  List<Widget> _content() {
    if (!_api.isLoggedIn) return [_message('로그인하면 나만 쓰는 단어를 추가할 수 있어요')];
    if (!_fromServer) return [_message('서버에서 카테고리를 불러오지 못해 지금은 추가할 수 없어요')];
    final words = _words ?? const <WordItem>[];
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: _ctrl,
              maxLength: 20,
              onSubmitted: (_) => _add(),
              decoration: InputDecoration(
                labelText: '추가할 단어',
                errorText: _error,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FilledButton(onPressed: _busy ? null : _add, child: const Text('추가')),
          ),
        ],
      ),
      if (_loadError != null)
        Row(children: [
          Expanded(child: Text(_loadError!, style: const TextStyle(fontSize: 12))),
          TextButton(onPressed: _load, child: const Text('다시 시도')),
        ])
      else if (_words == null)
        const LinearProgressIndicator()
      else if (words.isEmpty)
        _message('아직 추가한 단어가 없어요'),
      Flexible(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final w in words)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(w.text),
                subtitle: widget.inUse.contains(w.id) ? const Text('지금 뽑혀 있어요. 다른 단어를 뽑은 뒤 지울 수 있어요') : null,
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: '${w.text} 삭제',
                  onPressed: _busy || widget.inUse.contains(w.id) ? null : () => _delete(w),
                ),
              ),
          ],
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('‘${widget.category.name}’ 내 단어', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              const Text('내가 추가한 단어는 내 뽑기에만 나와요', style: TextStyle(fontSize: 13)),
              const SizedBox(height: 16),
              ..._content(),
            ],
          ),
        ),
      );
}
