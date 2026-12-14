import 'dart:convert';

import 'package:http/http.dart' as http;

/// 가짜 서버가 돌려줄 JSON 응답. 한글이 깨지지 않도록 UTF-8 바이트로 보낸다.
http.Response jsonReply(int status, Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});
