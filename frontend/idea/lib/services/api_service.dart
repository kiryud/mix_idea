import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

class ApiException implements Exception {
  final int statusCode;
  final int? code;
  final String message;

  ApiException({required this.statusCode, this.code, required this.message});

  @override
  String toString() => message;
}

/// 카테고리의 공용 단어와 내 뽑기에서 뺐는지.
typedef CategoryWord = ({String id, String text, bool excluded});

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  /// 배포 서버(dev). 모든 플랫폼이 같은 주소를 쓴다.
  static const String defaultBaseUrl = 'https://daelim.minq.live/team4';
  static const Set<String> _oldDefaultBaseUrls = {
    'http://localhost:8080',
    'http://10.0.2.2:8080',
  };

  static const String _prefBaseUrlKey = 'api_base_url';
  static const String _prefBaseUrlMigratedKey = 'api_base_url_migrated';
  static const String _prefSessionKey = 'api_user_session';

  String _baseUrl = '';
  UserSession? _session;
  bool _initialized = false;
  Completer<void>? _refreshCompleter;

  /// 토큰을 갱신하지 못해 로그아웃됐을 때 화면에 알린다.
  void Function()? onSessionExpired;

  UserSession? get session => _session;
  bool get isLoggedIn => _session != null && _session!.accessToken.isNotEmpty;
  String get baseUrl => _baseUrl;

  static String getDefaultBaseUrl() => defaultBaseUrl;

  /// 저장된 서버 주소를 읽는다. 예전 기본값(로컬 서버)을 쓰던 기기는 한 번만
  /// 새 기본값으로 옮기고, 다른 서버에서 받은 로그인 정보도 지운다.
  /// 그 뒤에 사용자가 직접 입력한 주소는 localhost라도 그대로 쓴다.
  static Future<String> loadBaseUrl(SharedPreferences prefs) async {
    final saved = prefs.getString(_prefBaseUrlKey);
    if (prefs.getBool(_prefBaseUrlMigratedKey) ?? false) {
      return saved ?? defaultBaseUrl;
    }
    await prefs.setBool(_prefBaseUrlMigratedKey, true);
    if (saved != null && !_oldDefaultBaseUrls.contains(saved)) return saved;
    await prefs.remove(_prefBaseUrlKey);
    await prefs.remove(_prefSessionKey);
    return defaultBaseUrl;
  }

  Future<void> init() async {
    if (_initialized) return;
    final prefs = await SharedPreferences.getInstance();
    _baseUrl = await loadBaseUrl(prefs);

    final sessionStr = prefs.getString(_prefSessionKey);
    if (sessionStr != null) {
      try {
        _session = UserSession.fromJson(jsonDecode(sessionStr));
      } catch (_) {
        await prefs.remove(_prefSessionKey);
      }
    }
    _initialized = true;
  }

  Future<void> setBaseUrl(String url) async {
    _baseUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefBaseUrlKey, _baseUrl);
  }

  Future<void> _saveSession(UserSession? session) async {
    _session = session;
    final prefs = await SharedPreferences.getInstance();
    if (session != null) {
      await prefs.setString(_prefSessionKey, jsonEncode(session.toJson()));
    } else {
      await prefs.remove(_prefSessionKey);
    }
  }

  Future<void> logout() async {
    await _saveSession(null);
  }

  Uri _uri(String path, [Map<String, dynamic>? queryParams]) {
    final cleanPath = path.startsWith('/') ? path : '/$path';
    final urlStr = '$_baseUrl$cleanPath';
    final uri = Uri.parse(urlStr);
    if (queryParams != null && queryParams.isNotEmpty) {
      return uri.replace(
        queryParameters: queryParams.map(
          (k, v) => MapEntry(k, v?.toString() ?? ''),
        ),
      );
    }
    return uri;
  }

  Future<dynamic> _request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    Map<String, dynamic>? queryParams,
    bool auth = true,
    bool retry = true,
  }) async {
    await init();
    final url = _uri(path, queryParams);
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (auth && _session != null && _session!.accessToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer ${_session!.accessToken}';
    }

    http.Response response;
    try {
      final reqBody = body != null ? jsonEncode(body) : null;
      switch (method.toUpperCase()) {
        case 'POST':
          response = await http.post(url, headers: headers, body: reqBody);
          break;
        case 'PUT':
          response = await http.put(url, headers: headers, body: reqBody);
          break;
        case 'DELETE':
          response = await http.delete(url, headers: headers, body: reqBody);
          break;
        case 'GET':
        default:
          response = await http.get(url, headers: headers);
          break;
      }
    } catch (e) {
      throw ApiException(
        statusCode: 0,
        message: '서버에 연결할 수 없습니다 ($_baseUrl).\n서버 실행 상태 및 네트워크를 확인해 주세요.',
      );
    }

    // 401 토큰 만료 처리
    if (response.statusCode == 401 && auth && retry && _session?.refreshToken != null) {
      final renewed = await _tryRefreshToken();
      if (renewed) {
        return _request(path,
            method: method,
            body: body,
            queryParams: queryParams,
            auth: auth,
            retry: false);
      }
      throw ApiException(statusCode: 401, message: '로그인이 만료되었어요. 다시 로그인해 주세요.');
    }

    dynamic responseData;
    try {
      if (response.body.isNotEmpty) {
        responseData = jsonDecode(utf8.decode(response.bodyBytes));
      }
    } catch (_) {
      responseData = null;
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return responseData;
    }

    String errorMsg = '요청을 처리하지 못했습니다 (HTTP ${response.statusCode})';
    int? errorCode;
    if (responseData is Map<String, dynamic>) {
      if (responseData['message'] != null) {
        errorMsg = responseData['message'].toString();
      }
      if (responseData['code'] is num) {
        errorCode = (responseData['code'] as num).toInt();
      }
    }

    throw ApiException(
      statusCode: response.statusCode,
      code: errorCode,
      message: errorMsg,
    );
  }

  Future<bool> _tryRefreshToken() async {
    if (_refreshCompleter != null) {
      await _refreshCompleter!.future;
      return isLoggedIn;
    }
    _refreshCompleter = Completer<void>();
    try {
      final refreshUrl = _uri('/app/user/refresh-token');
      final res = await http.post(
        refreshUrl,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'refreshToken': _session!.refreshToken}),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        final newAccess = data['accessToken'] as String?;
        if (newAccess != null && newAccess.isNotEmpty) {
          _session = UserSession(
            uid: _session!.uid,
            id: _session!.id,
            name: _session!.name,
            email: _session!.email,
            accessToken: newAccess,
            refreshToken: _session!.refreshToken,
          );
          await _saveSession(_session);
          _refreshCompleter!.complete();
          _refreshCompleter = null;
          return true;
        }
      }
    } catch (_) {}
    _refreshCompleter!.complete();
    _refreshCompleter = null;
    await logout();
    onSessionExpired?.call();
    return false;
  }

  // 1. 회원가입
  Future<void> signUp({
    required String id,
    required String pw,
    required String email,
    required String name,
    required String birth,
  }) async {
    await _request(
      '/app/user/sign-up',
      method: 'POST',
      auth: false,
      body: {
        'id': id,
        'pw': pw,
        'email': email,
        'name': name,
        'birth': birth,
      },
    );
  }

  // 2. 로그인
  Future<UserSession> login({
    required String id,
    required String pw,
  }) async {
    final res = await _request(
      '/app/user/login',
      method: 'POST',
      auth: false,
      body: {'id': id, 'pw': pw},
    );

    final accessToken = res['accessToken'] as String? ?? '';
    final refreshToken = res['refreshToken'] as String? ?? '';

    // 로그인 후 프로필 조회 시도
    String name = id;
    String email = '';
    String? uid;

    _session = UserSession(
      id: id,
      name: name,
      email: email,
      accessToken: accessToken,
      refreshToken: refreshToken,
    );

    try {
      final profile = await _request('/app/user/profile', auth: true);
      if (profile is Map<String, dynamic>) {
        name = profile['name'] as String? ?? id;
        email = profile['email'] as String? ?? '';
        uid = profile['uid'] as String?;
      }
    } catch (_) {}

    _session = UserSession(
      uid: uid,
      id: id,
      name: name,
      email: email,
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
    await _saveSession(_session);
    return _session!;
  }

  // 3. 카테고리 목록 조회
  Future<List<CategoryItem>> getCategories() async {
    final res = await _request('/app/categories', auth: true);
    final items = res['items'] as List<dynamic>? ?? [];
    return items.map((e) => CategoryItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  // 4. 새 카테고리 추가
  Future<CategoryItem> createCategory({
    required String name,
    String guideType = 'general',
  }) async {
    final res = await _request(
      '/app/categories',
      method: 'POST',
      auth: true,
      body: {'name': name, 'guideType': guideType},
    );
    final catData = res['category'] as Map<String, dynamic>? ?? res;
    return CategoryItem.fromJson(catData);
  }

  // 5. 단어 뽑기 (초기 뽑기 / 리롤 / 단어 고정 / 방향성)
  Future<List<WordItem>> drawWords({
    required String categoryId,
    List<String> lockedWordIds = const [],
    List<String> previousWordIds = const [],
    String direction = '',
  }) async {
    final res = await _request(
      '/app/words/draw',
      method: 'POST',
      auth: true,
      body: {
        'categoryId': categoryId,
        'lockedWordIds': lockedWordIds,
        'previousWordIds': previousWordIds,
        'direction': direction,
      },
    );
    final rawWords = res['words'] as List<dynamic>? ?? [];
    return rawWords
        .map((w) => WordItem.fromJson(w as Map<String, dynamic>))
        .toList();
  }

  IdeaItem _ideaFrom(dynamic res, String categoryName, List<WordItem> drawn) => IdeaItem.fromJson(
        res['idea'] as Map<String, dynamic>? ?? res,
        categoryName: categoryName,
        drawn: drawn,
      );

  // 6. 아이디어 생성
  Future<IdeaItem> createIdea({
    required String categoryId,
    required String categoryName,
    required List<WordItem> words,
    String direction = '',
  }) async {
    final res = await _request(
      '/app/ideas',
      method: 'POST',
      auth: true,
      body: {
        'categoryId': categoryId,
        'wordIds': words.map((w) => w.id).toList(),
        'direction': direction,
      },
    );
    return _ideaFrom(res, categoryName, words);
  }

  // 7. 아이디어 재조합 (다시 만들기)
  Future<IdeaItem> recombineIdea(IdeaItem original) async {
    final res = await _request(
      '/app/ideas/${original.id}/recombine',
      method: 'POST',
      auth: true,
    );
    return _ideaFrom(res, original.categoryName, original.words);
  }

  // 8. 분야별 후속 가이드 조회/생성
  Future<GuideItem> getGuide(String ideaId) async {
    final res = await _request(
      '/app/ideas/$ideaId/guide',
      method: 'POST',
      auth: true,
    );
    final guideData = res['guide'] as Map<String, dynamic>? ?? res;
    return GuideItem.fromJson(guideData);
  }

  // 9. 링크 공유
  Future<String> createShareLink(String ideaId) async {
    final res = await _request(
      '/app/shares',
      method: 'POST',
      auth: true,
      body: {'ideaId': ideaId},
    );
    // 서버는 설정값(SERVER_PUBLIC_URL)으로 주소를 만드는데, 설정이 없으면 localhost가 된다.
    // 앱이 지금 접속해 있는 서버 주소는 다른 기기에서도 열리므로 그 주소에 공유 코드를 붙인다.
    final code = res['shareCode'] as String? ?? '';
    if (code.isNotEmpty) return '$_baseUrl/s/$code';
    return res['shareUrl'] as String? ?? '';
  }

  // 10. 피드에 올리기
  Future<String> createPost(String ideaId) async {
    final res = await _request(
      '/app/posts',
      method: 'POST',
      auth: true,
      body: {'ideaId': ideaId},
    );
    return res['postId'] as String? ?? '';
  }

  // 11. 피드 목록 조회
  Future<List<PostItem>> getPosts({String sort = 'latest', int limit = 20}) async {
    final res = await _request(
      '/app/posts',
      method: 'GET',
      auth: true,
      queryParams: {'sort': sort, 'limit': limit},
    );
    final items = res['items'] as List<dynamic>? ?? [];
    return items.map((e) => PostItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  // 12. 피드 반응 (like, meh, dislike, null)
  /// 바뀐 뒤의 반응 수를 돌려준다. 서버가 주지 않으면 null.
  Future<ReactionCounts?> reactPost(String postId, String? kind) async {
    final res = await _request(
      '/app/posts/$postId/reaction',
      method: 'PUT',
      auth: true,
      body: {'kind': kind},
    );
    final counts = res is Map<String, dynamic> ? res['reactions'] : null;
    return counts is Map<String, dynamic> ? ReactionCounts.fromJson(counts) : null;
  }

  // 13. 내 저장 기록 (서버 DB)
  Future<List<Map<String, dynamic>>> getSavedIdeas() async {
    final res = await _request('/app/saved-ideas');
    return (res['items'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> saveIdea(String ideaId, List<String> tiers) async {
    final res = await _request(
      '/app/saved-ideas',
      method: 'POST',
      body: {'ideaId': ideaId, 'tiers': tiers},
    );
    return res['saved'] as Map<String, dynamic>;
  }

  Future<void> deleteSavedIdea(String ideaId) =>
      _request('/app/saved-ideas/${Uri.encodeComponent(ideaId)}', method: 'DELETE');

  // 14. 내가 추가한 단어 (본인 뽑기에만 나온다)
  Future<List<WordItem>> getMyWords(String categoryId) async {
    final res = await _request('/app/user-words', queryParams: {'categoryId': categoryId});
    final items = res['items'] as List<dynamic>? ?? [];
    return items.map((e) => WordItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<WordItem> addMyWord(String categoryId, String text) async {
    final res = await _request(
      '/app/user-words',
      method: 'POST',
      body: {'categoryId': categoryId, 'text': text},
    );
    return WordItem.fromJson(res as Map<String, dynamic>);
  }

  Future<void> deleteMyWord(String wordId) =>
      _request('/app/user-words/${Uri.encodeComponent(wordId)}', method: 'DELETE');

  // 15. 카테고리의 공용 단어를 내 뽑기에서만 빼고 되살리기
  Future<List<CategoryWord>> getCategoryWords(String categoryId) async {
    final res = await _request('/app/category-words', queryParams: {'categoryId': categoryId});
    return [
      for (final w in res['items'] as List<dynamic>? ?? [])
        (id: w['id'] as String, text: w['text'] as String, excluded: w['excluded'] as bool? ?? false),
    ];
  }

  Future<void> setWordExcluded(String categoryId, String wordId, bool excluded) => _request(
        '/app/category-words/${Uri.encodeComponent(wordId)}/excluded',
        method: 'PUT',
        body: {'categoryId': categoryId, 'excluded': excluded},
      );
}
