// =====================================================================
// ABHAYAM — REST API client over the PHP / MySQL backend.
// =====================================================================
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'app_config.dart';
import 'session_storage_stub.dart'
    if (dart.library.html) 'session_storage_web.dart';

// ---------- lightweight auth/session types ----------
class User {
  final String id;
  final String? phone;
  final String? email;
  final Map<String, dynamic> userMetadata;
  User({required this.id, this.phone, this.email, this.userMetadata = const {}});
}

class Session {
  final String accessToken;
  final String? refreshToken;
  final User user;
  Session({required this.accessToken, this.refreshToken, required this.user});
}

class AuthResponse {
  final User? user;
  final Session? session;
  AuthResponse({this.user, this.session});
}

// ---------- global client ----------
class _Client {
  final AuthApi auth = AuthApi();
  PgQuery from(String table) => PgQuery(table);
}

final supa = _Client();

// ---------- HTTP core ----------
class Api {
  static String? token;
  static String get base {
    if (kIsWeb) {
      final host = Uri.base.host.toLowerCase();
      if (host == 'localhost' || host == '127.0.0.1' || host.isEmpty || host.startsWith('192.168.') || host.startsWith('10.') || host.endsWith('.local')) {
        return AppConfig.apiBaseUrl;
      }
      return '/api_v2.php';
    }
    return AppConfig.apiBaseUrl;
  }

  static final Map<String, (DateTime, dynamic)> _cache = {};
  static int _cacheGeneration = 0;

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  static void invalidateCache([String? tablePrefix]) {
    _cacheGeneration++;
    if (tablePrefix != null && tablePrefix.isNotEmpty) {
      _cache.removeWhere((k, _) => k.contains(tablePrefix));
    } else {
      _cache.clear();
    }
  }

  static Future<dynamic> get(String path, {bool useCache = true, Duration ttl = const Duration(seconds: 2), Duration timeout = const Duration(seconds: 25)}) async {
    final generation = _cacheGeneration;
    final now = DateTime.now();
    if (useCache && _cache.containsKey(path)) {
      final item = _cache[path]!;
      if (now.difference(item.$1) < ttl) {
        return item.$2;
      }
    }
    final separator = path.contains('?') ? '&' : '?';
    final fetchPath = '$path${separator}_ts=${now.millisecondsSinceEpoch}';
    final res = _decode(await http
        .get(Uri.parse('$base$fetchPath'), headers: _headers)
        .timeout(timeout));
    if (useCache && res != null && generation == _cacheGeneration) {
      _cache[path] = (now, res);
    }
    return res;
  }

  static Future<dynamic> post(String path, dynamic body) async {
    invalidateCache();
    return _decode(await http
        .post(Uri.parse('$base$path'), headers: _headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 25)));
  }

  static Future<dynamic> patch(String path, dynamic body) async {
    invalidateCache();
    final url = Uri.parse('$base$path');
    try {
      final res = await http
          .patch(url, headers: _headers, body: jsonEncode(body))
          .timeout(const Duration(seconds: 25));
      return _decode(res);
    } catch (_) {
      // Fallback to PUT if PATCH fails or is blocked on some browsers
      try {
        final res = await http
            .put(url, headers: _headers, body: jsonEncode(body))
            .timeout(const Duration(seconds: 25));
        return _decode(res);
      } catch (_) {
        rethrow;
      }
    }
  }

  static Future<dynamic> delete(String path) async {
    invalidateCache();
    return _decode(await http
        .delete(Uri.parse('$base$path'), headers: _headers)
        .timeout(const Duration(seconds: 25)));
  }

  static dynamic _decode(http.Response r) {
    if (r.statusCode >= 400) {
      String errorMessage = r.body.trim();
      try {
        final firstBrace = errorMessage.indexOf('{');
        final firstBracket = errorMessage.indexOf('[');
        int start = -1;
        if (firstBrace != -1 && firstBracket != -1) {
          start = firstBrace < firstBracket ? firstBrace : firstBracket;
        } else if (firstBrace != -1) {
          start = firstBrace;
        } else if (firstBracket != -1) {
          start = firstBracket;
        }
        if (start >= 0) {
          errorMessage = errorMessage.substring(start);
        }
        final parsed = jsonDecode(errorMessage);
        if (parsed is Map) {
          if (parsed['error'] != null && parsed['error'].toString().trim().isNotEmpty) {
            errorMessage = parsed['error'].toString().trim();
          } else if (parsed['message'] != null && parsed['message'].toString().trim().isNotEmpty) {
            errorMessage = parsed['message'].toString().trim();
          }
        }
      } catch (_) {
        if (errorMessage.contains('<html') || errorMessage.contains('<!DOCTYPE')) {
          if (r.statusCode == 404) {
            errorMessage = '⚠️ Account not found or deleted. Please check your credentials or register for an account.';
          } else {
            errorMessage = 'Server error (${r.statusCode}). Please try again later.';
          }
        }
      }
      throw Exception(errorMessage);
    }
    if (r.body.isEmpty) return null;
    var body = r.body.trim();
    final firstBrace = body.indexOf('{');
    final firstBracket = body.indexOf('[');
    int start = -1;
    if (firstBrace != -1 && firstBracket != -1) {
      start = firstBrace < firstBracket ? firstBrace : firstBracket;
    } else if (firstBrace != -1) {
      start = firstBrace;
    } else if (firstBracket != -1) {
      start = firstBracket;
    }
    if (start > 0) {
      body = body.substring(start);
    }
    return jsonDecode(body);
  }
}

// ---------- auth ----------
class AuthApi {
  final sessionChanges = StreamController<void>.broadcast();
  Future<void> Function()? beforeSignOut;
  User? _user;
  Session? _session;
  User? get currentUser => _user;
  Session? get currentSession => _session;

  Future<void> restore() async {
    // If running in browser and the active session was closed (tab closed / browser reopened), do not restore session
    if (WebSessionStorage.isSupported && !WebSessionStorage.hasActiveSession()) {
      await signOut();
      return;
    }

    final p = await SharedPreferences.getInstance();
    final tok = p.getString('api_token');
    final prof = p.getString('api_profile');
    if (tok != null && prof != null) {
      Api.token = tok;
      _fromProfile(tok, jsonDecode(prof));
    }
  }

  Future<AuthResponse> signInWithPassword(
      {String? email, String? phone, required String password}) async {
    final r = await Api.post(
        '/auth/login', {'phone': _phone(email, phone), 'password': password});
    return _apply(r);
  }

  Future<AuthResponse> signUp(
      {String? email,
      String? phone,
      required String password,
      Map<String, dynamic>? data}) async {
    final body = {'phone': _phone(email, phone), 'password': password, ...?data};
    final r = await Api.post('/auth/register', body);
    return _apply(r);
  }

  Future<void> signOut() async {
    await beforeSignOut?.call();
    _user = null;
    _session = null;
    Api.token = null;
    WebSessionStorage.clearActiveSession();
    final p = await SharedPreferences.getInstance();
    await p.remove('api_token');
    await p.remove('api_profile');
    sessionChanges.add(null);
  }

  Future<AuthResponse> _apply(Map<String, dynamic> r) async {
    final tok = (r['token'] ?? '').toString();
    final sessId = (r['session_id'] ?? '').toString();
    Api.token = tok;
    WebSessionStorage.setActiveSession(tok);
    final prof = Map<String, dynamic>.from(r['profile'] ?? {});
    _fromProfile(tok, prof);
    
    // Create a copy of the profile without large base64 image data to prevent QuotaExceededError in browser local storage
    final storageProf = Map<String, dynamic>.from(prof);
    storageProf.remove('photo_url');
    storageProf.remove('photo');
    storageProf.remove('avatar_url');
    
    final p = await SharedPreferences.getInstance();
    await p.setString('api_token', tok);
    await p.setString('api_profile', jsonEncode(storageProf));
    if (sessId.isNotEmpty) {
      await p.setString('current_device_session_id', sessId);
    }
    return AuthResponse(user: _user, session: _session);
  }

  void _fromProfile(String tok, Map<String, dynamic> prof) {
    _user = User(
      id: (prof['id'] ?? '').toString(),
      phone: prof['phone']?.toString(),
      userMetadata: {
        'full_name': prof['full_name'],
        'phone': prof['phone'],
        'role': prof['role'],
        'volunteer_type': prof['volunteer_type'],
        'hospital_id': prof['hospital_id'],
        'hospital_name': prof['hospital_name'],
      },
    );
    _session = Session(accessToken: tok, refreshToken: tok, user: _user!);
    sessionChanges.add(null);
  }

  /// Save current session token so it can be restored after registering a new account
  String? _savedToken;
  Map<String, dynamic>? _savedUserMeta;
  void saveSession() {
    _savedToken = Api.token;
    _savedUserMeta = _user == null ? null : {
      'id': _user!.id,
      'phone': _user!.phone,
      'meta': _user!.userMetadata,
    };
  }

  void restoreSession() {
    final tok = _savedToken;
    final meta = _savedUserMeta;
    if (tok == null || tok.isEmpty || meta == null) return;
    Api.token = tok;
    _user = User(
      id: meta['id']?.toString() ?? '',
      phone: meta['phone']?.toString(),
      userMetadata: Map<String, dynamic>.from(meta['meta'] ?? {}),
    );
    _session = Session(accessToken: tok, refreshToken: tok, user: _user!);
    _savedToken = null;
    _savedUserMeta = null;
  }

  String _phone(String? email, String? phone) {
    final raw = (phone != null && phone.isNotEmpty) ? phone.trim() : (email ?? '').trim();
    if (raw.contains('@') || raw.toUpperCase().startsWith('BEN') || raw.startsWith('user_')) {
      return raw;
    }
    var p = raw.replaceAll(RegExp(r'\D'), '');
    if (p.length == 12 && p.startsWith('91')) {
      p = p.substring(2);
    } else if (p.length == 11 && p.startsWith('0')) {
      p = p.substring(1);
    }
    return p.isNotEmpty ? p : raw;
  }
}

// ---------- query builder (awaitable REST query) ----------
class PgQuery implements Future<dynamic> {
  final String table;
  final Map<String, String> _filters = {};
  final List<List<String>> _orGroups = []; // each: list of "col.op.val"
  String? _order;
  int? _limit;
  dynamic _insertBody; // Map or List
  Map<String, dynamic>? _updateBody;
  bool _isDelete = false;

  PgQuery(this.table);

  // select() is a no-op — the backend returns the needed columns/joins.
  PgQuery select([String cols = '*']) => this;

  PgQuery eq(String col, dynamic val) {
    _filters[col] = val == null ? 'is.null' : 'eq.$val';
    return this;
  }

  PgQuery neq(String col, dynamic val) {
    _filters[col] = 'neq.$val';
    return this;
  }

  // case-insensitive LIKE
  PgQuery ilike(String col, String pattern) {
    _filters[col] = 'like.$pattern';
    return this;
  }

  // OR filter, e.g. or('phone.eq.123,phone.eq.+91123') — applied client-side
  PgQuery or(String expr) {
    _orGroups.add(expr.split(','));
    return this;
  }

  PgQuery order(String col, {bool ascending = true}) {
    _order = '$col.${ascending ? 'asc' : 'desc'}';
    return this;
  }

  PgQuery limit(int n) {
    _limit = n;
    return this;
  }

  PgQuery insert(dynamic data) {
    _insertBody = data;
    return this;
  }

  PgQuery upsert(dynamic data) {
    _insertBody = data;
    return this;
  }

  PgQuery update(Map<String, dynamic> data) {
    _updateBody = data;
    return this;
  }

  PgQuery delete() {
    _isDelete = true;
    return this;
  }

  String get _qs {
    final parts = <String>[];
    _filters.forEach((k, v) => parts.add('$k=${Uri.encodeComponent(v)}'));
    if (_order != null) parts.add('order=$_order');
    if (_limit != null) parts.add('limit=$_limit');
    return parts.isEmpty ? '' : '?${parts.join('&')}';
  }

  bool get _joined =>
      table == 'volunteers' ||
      table == 'payments' ||
      table == 'nominee_links' ||
      table == 'sos_cases';

  Future<List<Map<String, dynamic>>> _runGet() async {
    final path = _joined ? '/$table' : '/rest/$table$_qs';
    final res = await Api.get(path);
    var rows = ((res as List?) ?? []).map((e) => Map<String, dynamic>.from(e)).toList();
    // Always enforce query filters client-side for safety across all tables
    if (_filters.isNotEmpty) {
      rows = rows.where((r) {
        return _filters.entries.every((f) {
          if (!f.value.startsWith('eq.')) return true;
          final expected = f.value.substring(3).toLowerCase();
          final actual = '${r[f.key]}'.toLowerCase();
          return actual == expected;
        });
      }).toList();
    }
    if (_joined && _order != null) {
      final p = _order!.split('.');
      final desc = p.length > 1 && p[1] == 'desc';
      rows.sort((a, b) {
        final x = '${a[p[0]]}', y = '${b[p[0]]}';
        return desc ? y.compareTo(x) : x.compareTo(y);
      });
    }
    // OR groups (client-side)
    for (final group in _orGroups) {
      rows = rows.where((r) {
        return group.any((cond) {
          final parts = cond.split('.');
          if (parts.length < 3) return true;
          final col = parts[0], op = parts[1], val = parts.sublist(2).join('.');
          final rv = '${r[col]}';
          return op == 'eq' ? rv == val : true;
        });
      }).toList();
    }
    return rows;
  }

  Future<dynamic>? _cachedFuture;

  Future<dynamic> _exec() {
    _cachedFuture ??= _doExec();
    return _cachedFuture!;
  }

  Future<dynamic> _doExec() {
    if (_insertBody != null) return Api.post('/rest/$table', _insertBody);
    if (_updateBody != null) return Api.patch('/rest/$table$_qs', _updateBody);
    if (_isDelete) return Api.delete('/rest/$table$_qs');
    return _runGet();
  }

  Future<Map<String, dynamic>?> maybeSingle() async {
    final r = await _exec();
    if (r is List) return r.isEmpty ? null : Map<String, dynamic>.from(r.first);
    if (r is Map) return Map<String, dynamic>.from(r);
    return null;
  }

  Future<Map<String, dynamic>> single() async {
    final r = await maybeSingle();
    if (r == null) throw Exception('No row found');
    return r;
  }

  PgStream stream({required List<String> primaryKey, bool emitErrors = false}) => PgStream(table, emitErrors: emitErrors);

  // ----- Future delegation (makes `await supa.from(...)...` work) -----
  @override
  Future<R> then<R>(FutureOr<R> Function(dynamic) onValue, {Function? onError}) =>
      _exec().then(onValue, onError: onError);
  @override
  Future<dynamic> catchError(Function onError, {bool Function(Object)? test}) =>
      _exec().catchError(onError, test: test);
  @override
  Future<dynamic> whenComplete(FutureOr<void> Function() action) =>
      _exec().whenComplete(action);
  @override
  Stream<dynamic> asStream() => _exec().asStream();
  @override
  Future<dynamic> timeout(Duration timeLimit, {FutureOr<dynamic> Function()? onTimeout}) =>
      _exec().timeout(timeLimit, onTimeout: onTimeout);
}

// ---------- realtime via polling ----------
class PgStream {
  final bool emitErrors;
  final String table;
  final Map<String, String> _filters = {};
  String? _order;
  PgStream(this.table, {this.emitErrors = false});

  PgStream eq(String col, dynamic val) {
    _filters[col] = 'eq.$val';
    return this;
  }

  PgStream order(String col, {bool ascending = true}) {
    _order = '$col.${ascending ? 'asc' : 'desc'}';
    return this;
  }

  Stream<List<Map<String, dynamic>>> _base() {
    late StreamController<List<Map<String, dynamic>>> ctrl;
    Timer? timer;
    List<Map<String, dynamic>>? lastRows;
    bool fetching = false;
    Future<void> tick() async {
      if (fetching) return;
      fetching = true;
      try {
        final qb = PgQuery(table);
        _filters.forEach((k, v) => qb._filters[k] = v);
        if (_order != null) {
          final p = _order!.split('.');
          qb.order(p[0], ascending: !(p.length > 1 && p[1] == 'desc'));
        }
        final rows = await qb._runGet();
        if (!ctrl.isClosed) {
          final encodedNew = jsonEncode(rows);
          final encodedOld = jsonEncode(lastRows);
          if (lastRows == null || encodedNew != encodedOld) {
            lastRows = rows;
            ctrl.add(rows);
          }
        }
      } catch (error, stack) {
        if (emitErrors && !ctrl.isClosed) ctrl.addError(error, stack);
      } finally {
        fetching = false;
      }
    }

    ctrl = StreamController<List<Map<String, dynamic>>>.broadcast(
      onListen: () {
        tick();
        timer = Timer.periodic(const Duration(seconds: 10), (_) => tick());
      },
      onCancel: () => timer?.cancel(),
    );
    return ctrl.stream;
  }

  Stream<T> map<T>(T Function(List<Map<String, dynamic>>) f) => _base().map(f);
}
