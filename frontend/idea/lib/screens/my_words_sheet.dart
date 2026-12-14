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
  List<CategoryWord> _categoryWords = const [];
  String? _loadError;
  String? _error;

  /// 응답을 기다리는 단어의 id. 추가는 [_adding]으로 표시한다. 다른 버튼은 그대로 쓸 수 있다.
  final _pending = <String>{};
  static const _adding = 'adding';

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
      final categoryWords = await _api.getCategoryWords(widget.category.id);
      if (mounted) setState(() => _categoryWords = categoryWords);
    } catch (e) {
      if (mounted) setState(() => _loadError = '단어 목록을 불러오지 못했어요. 추가는 할 수 있어요.\n$e');
    }
  }

  Future<void> _run(String key, Future<void> Function() action) async {
    if (!_pending.add(key)) return;
    setState(() => _error = null);
    try {
      await action();
    } catch (e) {
      _error = '$e';
    }
    _pending.remove(key);
    if (mounted) setState(() {});
  }

  Future<void> _add() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    await _run(_adding, () async {
      final word = await _api.addMyWord(widget.category.id, text);
      if (mounted) _ctrl.clear();
      _words == null ? await _load() : _words = [..._words!, word];
    });
  }

  Future<void> _delete(WordItem word) => _run(word.id, () async {
        await _api.deleteMyWord(word.id);
        _words = _words!.where((w) => w.id != word.id).toList();
      });

  Future<void> _toggle(CategoryWord word) => _run(word.id, () async {
        await _api.setWordExcluded(widget.category.id, word.id, !word.excluded);
        _categoryWords = [
          for (final w in _categoryWords) w.id == word.id ? (id: w.id, text: w.text, excluded: !w.excluded) : w,
        ];
      });

  Widget _message(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Text(text, textAlign: TextAlign.center),
      );

  List<Widget> _content() {
    if (!_api.isLoggedIn) return [_message('로그인하면 단어를 추가하거나 뺄 수 있어요')];
    if (!_fromServer) return [_message('서버에서 카테고리를 불러오지 못해 지금은 관리할 수 없어요')];
    final words = _words ?? const <WordItem>[];
    final excludedCount = _categoryWords.where((w) => w.excluded).length;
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
            child: FilledButton(onPressed: _add, child: const Text('추가')),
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
                  onPressed: _pending.contains(w.id) || widget.inUse.contains(w.id) ? null : () => _delete(w),
                ),
              ),
            if (_categoryWords.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 4),
                child: Text(
                  '이 카테고리 단어 ${_categoryWords.length}개${excludedCount > 0 ? ' · 뺀 단어 $excludedCount개' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            for (final w in _categoryWords)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  w.text,
                  style: w.excluded ? const TextStyle(color: Colors.grey, decoration: TextDecoration.lineThrough) : null,
                ),
                trailing: Tooltip(
                  message: w.excluded ? '${w.text} 되살리기' : '${w.text} 내 뽑기에서 빼기',
                  child: TextButton(
                    onPressed: _pending.contains(w.id) ? null : () => _toggle(w),
                    child: Text(w.excluded ? '되살리기' : '빼기'),
                  ),
                ),
              ),
          ],
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
          padding: EdgeInsets.fromLTRB(20, 20, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('‘${widget.category.name}’ 카테고리 관리', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              const Text('추가하거나 뺀 단어는 내 뽑기에만 적용돼요', style: TextStyle(fontSize: 13)),
              const SizedBox(height: 16),
              ..._content(),
            ],
          ),
        ),
      );
}
