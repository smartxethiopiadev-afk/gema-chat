import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';

const ink = Color(0xFF0E2A24), paper = Color(0xFFF2F6F3), gold = Color(0xFFF2B705), red = Color(0xFFB3362B);

void main() => runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Gemma Chat',
      theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: ink, primary: ink, surface: paper),
          scaffoldBackgroundColor: paper),
      home: const Chat(),
    ));

class Msg {
  Msg(this.text, {this.me = false, this.error = false, this.detail = ''});
  final String text, detail;
  final bool me, error;
}

class Chat extends StatefulWidget {
  const Chat({super.key});
  @override
  State<Chat> createState() => _ChatState();
}

class _ChatState extends State<Chat> {
  final api = Api();
  final input = TextEditingController();
  final msgs = <Msg>[];
  final history = <Map<String, String>>[];
  bool busy = false, connecting = false;
  String lastQuestion = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    api.repo = p.getString('repo') ?? '';
    api.key = p.getString('key') ?? '';
    if (api.repo.isNotEmpty) connect();
  }

  Future<void> connect() async {
    setState(() => connecting = true);
    try {
      await api.connect();
    } on ChatError catch (e) {
      addError(e);
    }
    if (mounted) setState(() => connecting = false);
  }

  void addError(ChatError e) {
    if (mounted) setState(() => msgs.add(Msg(e.message, error: true, detail: e.detail)));
  }

  Future<void> send(String text, {bool retry = false}) async {
    final q = text.trim();
    if (q.isEmpty || busy) return;
    lastQuestion = q;
    input.clear();
    setState(() {
      busy = true;
      if (!retry) msgs.add(Msg(q, me: true));
    });
    final recent = history.length > 6 ? history.sublist(history.length - 6) : history;
    final turn = {'role': 'user', 'content': q};
    try {
      final a = await api.ask([...recent, turn]);
      history.addAll([turn, {'role': 'assistant', 'content': a}]);
      if (mounted) setState(() => msgs.add(Msg(a)));
    } on ChatError catch (e) {
      addError(e);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> settings() async {
    final repo = TextEditingController(text: api.repo);
    final key = TextEditingController(text: api.key);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: repo, decoration: const InputDecoration(labelText: 'GitHub repo (username/repo)')),
          TextField(controller: key, obscureText: true, decoration: const InputDecoration(labelText: 'API key')),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('አስቀምጥ እና አገናኝ')),
        ]),
      ),
    );
    if (ok != true) return;
    api.repo = repo.text.trim().replaceFirst('https://github.com/', '').replaceAll(RegExp(r'(\.git|/)$'), '');
    api.key = key.text.trim();
    final p = await SharedPreferences.getInstance();
    await p.setString('repo', api.repo);
    await p.setString('key', api.key);
    connect();
  }

  Widget bubble(Msg m) => Align(
        alignment: m.me ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .84),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: m.me ? ink : (m.error ? const Color(0xFFFCEBE8) : Colors.white),
            border: m.error ? Border.all(color: red) : null,
            borderRadius: BorderRadius.circular(20).copyWith(
                bottomRight: m.me ? const Radius.circular(4) : null,
                bottomLeft: m.me ? null : const Radius.circular(4)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SelectableText(m.text, style: TextStyle(fontSize: 16, height: 1.45, color: m.me ? Colors.white : ink)),
            if (m.detail.isNotEmpty)
              Text(m.detail, maxLines: 3, style: const TextStyle(fontSize: 11, color: red)),
            if (m.error && lastQuestion.isNotEmpty && m == msgs.last)
              TextButton(onPressed: () => send(lastQuestion, retry: true), child: const Text('እንደገና ሞክር')),
            if (!m.me && !m.error)
              IconButton(
                  icon: const Icon(Icons.copy, size: 18),
                  tooltip: 'ቅዳ',
                  onPressed: () => Clipboard.setData(ClipboardData(text: m.text))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final online = api.url != null;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: ink,
        foregroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(bottom: Radius.circular(28))),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Gemma Chat', style: TextStyle(fontWeight: FontWeight.w800)),
          Row(children: [
            Icon(Icons.circle, size: 9, color: online ? gold : Colors.white38),
            const SizedBox(width: 6),
            Text(connecting ? 'በማገናኘት ላይ…' : (online ? 'AI በርቷል' : 'AI ጠፍቷል'),
                style: const TextStyle(fontSize: 12)),
          ]),
        ]),
        actions: [
          IconButton(tooltip: 'አድስ', icon: const Icon(Icons.refresh), onPressed: connecting ? null : connect),
          IconButton(tooltip: 'ቅንብር', icon: const Icon(Icons.settings), onPressed: settings),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: msgs.isEmpty
                ? Center(
                    child: Wrap(direction: Axis.vertical, spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    const Icon(Icons.auto_awesome, size: 56, color: gold),
                    const Text('ምን ልርዳህ?', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: ink)),
                    for (final s in ['ስለ ኢትዮጵያ ንገረኝ', 'Explain photosynthesis'])
                      ActionChip(label: Text(s), onPressed: () => send(s)),
                  ]))
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(14),
                    itemCount: msgs.length,
                    itemBuilder: (_, i) => bubble(msgs[msgs.length - 1 - i])),
          ),
          if (busy) const LinearProgressIndicator(color: gold),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: input,
                  minLines: 1,
                  maxLines: 4,
                  decoration: InputDecoration(
                      hintText: 'ጥያቄህን ጻፍ…',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none)),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: gold, foregroundColor: ink, minimumSize: const Size(52, 52)),
                  tooltip: 'ላክ',
                  onPressed: busy ? null : () => send(input.text),
                  icon: const Icon(Icons.arrow_upward)),
            ]),
          ),
        ]),
      ),
    );
  }
}
