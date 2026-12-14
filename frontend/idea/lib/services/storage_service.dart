import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import 'api_service.dart';

class SavedRecord {
  final String id; // timestamp or ideaId
  final String categoryName;
  final DateTime at;
  final IdeaItem idea;
  final GuideItem? guide;

  SavedRecord({
    required this.id,
    required this.categoryName,
    required this.at,
    required this.idea,
    this.guide,
  });

  factory SavedRecord.fromJson(Map<String, dynamic> json) {
    return SavedRecord(
      id: json['id'] as String? ?? '',
      categoryName: json['categoryName'] as String? ?? '',
      at: DateTime.tryParse(json['at'] as String? ?? '') ?? DateTime.now(),
      idea: IdeaItem.fromJson(json['idea'] as Map<String, dynamic>),
      guide: json['guide'] != null
          ? GuideItem.fromJson(json['guide'] as Map<String, dynamic>)
          : null,
    );
  }

  /// 서버 저장 기록. 서버의 단어에는 등급이 없어서 저장할 때 보낸 등급을 다시 붙인다.
  factory SavedRecord.fromServer(Map<String, dynamic> json) {
    final idea = Map<String, dynamic>.from(json['idea'] as Map);
    final tiers = (json['tiers'] as List<dynamic>? ?? []).cast<String>();
    final words = idea['words'] as List<dynamic>? ?? [];
    idea['words'] = [
      for (var i = 0; i < words.length; i++)
        {...words[i] as Map<String, dynamic>, 'tier': i < tiers.length ? tiers[i] : Tier.rare.name},
    ];
    final categoryName = json['categoryName'] as String? ?? '';
    final guide = json['guide'];
    return SavedRecord(
      id: idea['id'] as String? ?? '',
      categoryName: categoryName,
      at: (DateTime.tryParse(json['savedAt'] as String? ?? '') ?? DateTime.now()).toLocal(),
      idea: IdeaItem.fromJson(idea, categoryName: categoryName),
      guide: guide is Map<String, dynamic> ? GuideItem.fromJson(guide) : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'categoryName': categoryName,
        'at': at.toIso8601String(),
        'idea': idea.toJson(),
        'guide': guide?.toJson(),
      };
}

/// 저장한 곳. 로그인했는데도 기기에 저장한 경우는 이유를 나눠 화면에서 알려 준다.
enum SavedTo { server, device, deviceNoServerApi, deviceLocalIdea }

/// 아이디어 기록. 로그인하면 서버 DB에, 로그인하지 않으면 이 기기에 저장한다.
class StorageService extends ChangeNotifier {
  static final StorageService _instance = StorageService._internal();
  factory StorageService() => _instance;
  StorageService._internal();

  static const String _key = 'saved_idea_records';
  final List<SavedRecord> _records = [];
  bool _loaded = false;

  final ApiService _api = ApiService();
  List<SavedRecord> _serverRecords = [];
  String? _serverAccount; // _serverRecords가 누구의 기록인지
  String? _noApiAccount; // 저장 API가 아직 없는 서버에 로그인한 계정
  int _serverChanges = 0;

  /// 같은 아이디라도 서버가 다르면 다른 계정이다. 로그인하지 않았으면 null.
  String? get _account => _api.isLoggedIn ? '${_api.baseUrl}|${_api.session!.id}' : null;

  List<SavedRecord> get _mine =>
      _account != null && _serverAccount == _account ? _serverRecords : const [];

  /// 이 계정의 기록을 서버에 저장하는지 여부. 저장 API가 없는 서버면 false.
  bool get usesServer => _account != null && _noApiAccount != _account;

  /// 화면에 보여 줄 기록. 로그인하면 서버 기록 뒤에 이 기기에만 있는 기록을 붙인다.
  List<SavedRecord> get records {
    final ids = _mine.map((r) => r.id).toSet();
    return List.unmodifiable([..._mine, ..._records.where((r) => !ids.contains(r.id))]);
  }

  bool isOnServer(String id) => _mine.any((r) => r.id == id);

  /// 서버에서 내 기록을 다시 읽는다. 실패하면 ApiException을 그대로 던진다.
  Future<void> refresh() async {
    final account = _account;
    if (account == null) return;
    int seen;
    do {
      seen = _serverChanges;
      List<SavedRecord> loaded;
      var noApi = false;
      try {
        loaded = (await _api.getSavedIdeas()).map(SavedRecord.fromServer).toList();
      } on ApiException catch (e) {
        // 저장 API가 아직 배포되지 않은 서버는 404를 준다.
        if (e.statusCode != 404) rethrow;
        loaded = [];
        noApi = true;
      }
      if (_account != account) return;
      if (seen != _serverChanges) continue; // 읽는 사이 저장·삭제했으면 다시 읽는다.
      _serverRecords = loaded;
      _serverAccount = account;
      _noApiAccount = noApi ? account : null;
    } while (seen != _serverChanges);
    notifyListeners();
  }

  Future<void> init() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final jsonList = prefs.getStringList(_key) ?? [];
    _records.clear();
    for (final str in jsonList) {
      try {
        _records.add(SavedRecord.fromJson(jsonDecode(str)));
      } catch (_) {}
    }
    _loaded = true;
    notifyListeners();
  }

  /// 로그인했으면 서버에, 아니면 기기에 저장한다. 서버 저장이 실패하면
  /// 기기에 몰래 저장하지 않고 ApiException을 던진다.
  Future<SavedTo> save(IdeaItem idea, {GuideItem? guide}) async {
    await init();
    final account = _account;
    if (account == null) {
      await _saveOnDevice(idea, guide);
      return SavedTo.device;
    }
    if (idea.id.isEmpty || idea.id.startsWith('local_')) {
      await _saveOnDevice(idea, guide);
      return SavedTo.deviceLocalIdea;
    }

    final Map<String, dynamic> saved;
    try {
      final tiers = idea.words.length == 3 ? idea.words.map((w) => w.tier.name).toList() : <String>[];
      saved = await _api.saveIdea(idea.id, tiers);
    } on ApiException catch (e) {
      if (e.statusCode != 404) rethrow;
      // 404는 저장 API가 없는 서버이거나, 서버에 그 아이디어가 없다는 뜻이다.
      await refresh();
      if (_account != account || usesServer) rethrow;
      await _saveOnDevice(idea, guide);
      return SavedTo.deviceNoServerApi;
    }
    _serverChanges++;
    if (_serverAccount == account) {
      _serverRecords = [
        SavedRecord.fromServer(saved),
        ..._serverRecords.where((r) => r.id != idea.id),
      ];
      _noApiAccount = null;
      notifyListeners();
    } else {
      // 목록을 아직 못 읽었을 뿐 저장은 끝났다. 기록 화면을 열 때 다시 읽는다.
      refresh().ignore();
    }
    return SavedTo.server;
  }

  Future<void> _saveOnDevice(IdeaItem idea, GuideItem? guide) async {
    final record = SavedRecord(
      id: idea.id.isNotEmpty ? idea.id : DateTime.now().millisecondsSinceEpoch.toString(),
      categoryName: idea.categoryName,
      at: DateTime.now(),
      idea: idea,
      guide: guide,
    );
    _records.removeWhere((r) => r.id == record.id);
    _records.insert(0, record);
    await _persist();
    notifyListeners();
  }

  /// 서버 기록이면 서버에서 먼저 지운다. 실패하면 목록을 그대로 두고 예외를 던진다.
  Future<void> remove(String id) async {
    await init();
    final account = _account;
    if (isOnServer(id)) {
      await _api.deleteSavedIdea(id);
      _serverChanges++;
      if (_serverAccount == account) {
        _serverRecords = _serverRecords.where((r) => r.id != id).toList();
      }
    }
    _records.removeWhere((r) => r.id == id);
    await _persist();
    notifyListeners();
  }

  bool isSaved(String id) {
    if (id.isEmpty) return false;
    return usesServer ? isOnServer(id) : _records.any((r) => r.id == id);
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = _records.map((r) => jsonEncode(r.toJson())).toList();
    await prefs.setStringList(_key, jsonList);
  }
}

