import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

class ChatError implements Exception {
  ChatError(this.message, [this.detail = '']);
  final String message, detail;
}

class Api {
  String repo = '', key = '';
  String? url;

  Future<void> connect() async {
    url = null;
    if (repo.isEmpty || key.isEmpty) {
      throw ChatError('መጀመሪያ ⚙️ ውስጥ repo እና API key አስገባ።');
    }
    final r = await _guard(() => http.get(
        Uri.parse('https://api.github.com/repos/$repo/contents/url.txt?ref=server-url'),
        headers: {'Accept': 'application/vnd.github.raw+json'}).timeout(const Duration(seconds: 20)));
    if (r.statusCode == 404) {
      throw ChatError('Server አልተገኘም። repo ስሙን አረጋግጥ፣ ከዛ "AI Run" አስነሳ።', 'GitHub 404');
    }
    if (r.statusCode != 200) {
      throw ChatError('GitHub አልመለሰም። ትንሽ ቆይተህ ሞክር።', 'HTTP ${r.statusCode}');
    }
    final u = r.body.trim();
    if (!u.startsWith('https://')) {
      throw ChatError('AI server ጠፍቷል። GitHub → Actions → AI Run → Run workflow።');
    }
    final h = await _guard(() => http.get(Uri.parse('$u/health')).timeout(const Duration(seconds: 20)));
    if (h.statusCode != 200) {
      throw ChatError('Server ገና አልተዘጋጀም ወይም ቆሟል።', 'HTTP ${h.statusCode}');
    }
    url = u;
  }

  Future<String> ask(List<Map<String, String>> messages) async {
    if (url == null) await connect();
    final r = await _guard(() => http
        .post(Uri.parse('$url/v1/chat/completions'),
            headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $key'},
            body: jsonEncode({'messages': messages, 'max_tokens': 400}))
        .timeout(const Duration(seconds: 100)));
    if (r.statusCode == 401) throw ChatError('API key ትክክል አይደለም።', 'HTTP 401');
    if (r.statusCode != 200) {
      url = null;
      throw ChatError('AI መልስ መስጠት አልቻለም። Actions log ተመልከት።', 'HTTP ${r.statusCode}');
    }
    try {
      final data = jsonDecode(utf8.decode(r.bodyBytes));
      return (data['choices'][0]['message']['content'] as String).trim();
    } catch (e) {
      throw ChatError('ያልተጠበቀ መልስ መጣ።', '$e');
    }
  }

  Future<http.Response> _guard(Future<http.Response> Function() f) async {
    try {
      return await f();
    } on TimeoutException {
      url = null;
      throw ChatError('ጊዜው አለፈ። አጭር ጥያቄ ሞክር።', 'timeout');
    } catch (e) {
      url = null;
      throw ChatError('ግንኙነት የለም። Internet እና server አረጋግጥ።', '$e');
    }
  }
}
