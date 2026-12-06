/// Meeting notes made on the device from a transcript (PRD 12): who spoke, a short summary
/// of the most central sentences, decisions, and action items with an owner and a due day.
/// Plain rules, no model and no network, so it works the same on every device.
library;

class Utterance {
  const Utterance(this.speaker, this.text);
  final String? speaker;
  final String text;
}

class ActionItem {
  const ActionItem({required this.title, required this.sentence, this.owner, this.mine = false, this.due, this.dueText});

  /// Short task title ("Send the deck to Rhea").
  final String title;

  /// The sentence it came from, for context.
  final String sentence;

  /// Who said they'd do it, or who was asked (null when unclear).
  final String? owner;

  /// True when it's yours: you said "I'll…", or someone asked you.
  final bool mine;
  final DateTime? due;
  final String? dueText;
}

class MeetingNotes {
  const MeetingNotes({required this.summary, required this.decisions, required this.actions, required this.speakers, required this.words});
  final List<String> summary;
  final List<String> decisions;
  final List<ActionItem> actions;

  /// Speaker → share of words (0–1), largest first.
  final Map<String, double> speakers;
  final int words;
}

abstract final class MeetingNotesMaker {
  /// [me]: the user's name, to tell "I'll do it" by them from "I'll do it" by others.
  /// [now]: for turning "Friday" or "tomorrow" into a date.
  static MeetingNotes make(String transcript, {String? me, required DateTime now}) {
    final utts = parse(transcript);
    final sentences = <Utterance>[
      for (final u in utts)
        for (final s in _sentences(u.text)) Utterance(u.speaker, s),
    ];

    // Speaker shares.
    final wordsBy = <String, int>{};
    var total = 0;
    for (final u in utts) {
      final n = _words(u.text).length;
      total += n;
      if (u.speaker != null) wordsBy[u.speaker!] = (wordsBy[u.speaker!] ?? 0) + n;
    }
    final spoken = wordsBy.values.fold(0, (a, b) => a + b);
    final speakers = {
      for (final e in (wordsBy.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
        e.key: spoken == 0 ? 0.0 : e.value / spoken,
    };

    final meName = me?.trim().toLowerCase();
    bool isMe(String? s) => s != null && meName != null && meName.isNotEmpty && s.toLowerCase().split(' ').first == meName.split(' ').first;

    final actions = <ActionItem>[];
    final decisions = <String>[];
    final seen = <String>{};
    for (var i = 0; i < sentences.length; i++) {
      final u = sentences[i];
      final s = u.text;
      if (_decision.hasMatch(s) && !s.trim().endsWith('?')) {
        decisions.add(s);
        continue;
      }
      final a = _action(u, next: i + 1 < sentences.length ? sentences[i + 1] : null, isMe: isMe, now: now);
      if (a != null && seen.add(a.title.toLowerCase())) actions.add(a);
    }

    return MeetingNotes(
      summary: _summary(sentences.map((s) => s.text).toList(), exclude: {...decisions, for (final a in actions) a.sentence}),
      decisions: decisions,
      actions: actions,
      speakers: speakers,
      words: total,
    );
  }

  // ── Parsing ─────────────────────────────────────────────────────────────

  static final _vttVoice = RegExp(r'^<v\s+([^>]+)>(.*?)(</v>)?$');
  static final _speakerLine = RegExp(r"^([A-Z][\w.'\- ]{0,30}?)\s*(?:\(\d[\d:]*\))?\s*:\s+(.+)$");
  static final _timing = RegExp(r'^\d{1,2}:\d{2}(:\d{2})?([.,]\d{1,3})?\s*-->\s*');
  static final _bracketTime = RegExp(r'^\[?\d{1,2}:\d{2}(:\d{2})?\]?\s*');

  /// Reads plain text ("Name: words"), WebVTT (Zoom, Teams, Meet) or SRT.
  static List<Utterance> parse(String raw) {
    final out = <Utterance>[];
    String? pending; // speaker from a line of its own ("Rhea" then the words)
    for (var line in raw.replaceAll('\r', '').split('\n')) {
      line = line.trim();
      if (line.isEmpty || line == 'WEBVTT' || line.startsWith('NOTE') || _timing.hasMatch(line) || RegExp(r'^\d+$').hasMatch(line)) continue;
      line = line.replaceFirst(_bracketTime, '');
      final v = _vttVoice.firstMatch(line);
      if (v != null) {
        _add(out, v.group(1)!.trim(), v.group(2)!.trim());
        continue;
      }
      final m = _speakerLine.firstMatch(line);
      if (m != null && !_notASpeaker.contains(m.group(1)!.toLowerCase())) {
        _add(out, m.group(1)!.trim(), m.group(2)!.trim());
        pending = null;
        continue;
      }
      _add(out, pending ?? (out.isEmpty ? null : out.last.speaker), line);
    }
    return out;
  }

  static const _notASpeaker = {'note', 'action item', 'todo', 'decision', 'agenda', 'next steps', 'summary', 'http', 'https'};

  /// Joins a line to the previous one when the same person keeps talking.
  static void _add(List<Utterance> out, String? speaker, String text) {
    if (text.isEmpty) return;
    if (out.isNotEmpty && out.last.speaker == speaker) {
      out[out.length - 1] = Utterance(speaker, '${out.last.text} $text');
    } else {
      out.add(Utterance(speaker, text));
    }
  }

  static List<String> _sentences(String text) => text
      .split(RegExp(r'(?<=[.!?])\s+'))
      .map((s) => s.trim())
      .where((s) => _words(s).length >= 3)
      .toList();

  static List<String> _words(String s) => RegExp(r"[A-Za-z0-9']+").allMatches(s).map((m) => m.group(0)!.toLowerCase()).toList();

  // ── Decisions and actions ───────────────────────────────────────────────

  static final _decision = RegExp(
      r"\b(we (?:decided|agreed|are going with|'re going with|will go with|'ll go with)|let's go with|decision is|it's decided|agreed to|we settled on|final answer)\b",
      caseSensitive: false);

  static final _selfCommit = RegExp(r"\b(I'll|I will|I'm going to|I am going to|let me|I can take|I'll take|I'll handle)\b\s*", caseSensitive: false);
  static final _askOther = RegExp(r"\b(can you|could you|would you|will you|you'll|please)\b\s*", caseSensitive: false);
  static final _team = RegExp(r"\b(action item:?|to-?do:?|next step:?|follow[- ]up:?|we need to|we should|someone needs to|need to)\b\s*",
      caseSensitive: false);
  static final _vague = RegExp(r"^(it|that|this|so|be|have|think|guess|see|say|know|mean|try)\b", caseSensitive: false);

  static ActionItem? _action(Utterance u, {Utterance? next, required bool Function(String?) isMe, required DateTime now}) {
    final s = u.text;
    String? rest;
    String? owner;
    var mine = false;
    final self = _selfCommit.firstMatch(s);
    final ask = _askOther.firstMatch(s);
    final team = _team.firstMatch(s);
    if (self != null) {
      rest = s.substring(self.end);
      owner = u.speaker;
      mine = u.speaker == null || isMe(u.speaker);
    } else if (ask != null && (s.trim().endsWith('?') || ask.group(1)!.toLowerCase() == 'please' || ask.group(1)!.toLowerCase() == "you'll")) {
      rest = s.substring(ask.end);
      // Asked of the next speaker, if they answer.
      owner = next?.speaker != null && next!.speaker != u.speaker ? next.speaker : null;
      mine = owner != null && isMe(owner);
    } else if (team != null) {
      rest = s.substring(team.end);
    }
    if (rest == null) return null;
    final (title, dueText, due) = _clean(rest, now);
    if (title == null) return null;
    return ActionItem(title: title, sentence: s, owner: owner, mine: mine, due: due, dueText: dueText);
  }

  static final _due = RegExp(
      r'\b(?:by|before|on|until)?\s*(today|tonight|tomorrow|end of (?:the )?(?:day|week)|eod|eow|next week|monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b',
      caseSensitive: false);

  static (String?, String?, DateTime?) _clean(String rest, DateTime now) {
    var t = rest.trim();
    String? dueText;
    DateTime? due;
    final d = _due.firstMatch(t);
    if (d != null) {
      dueText = d.group(1)!.toLowerCase();
      due = _dueDate(dueText, now);
      t = (t.substring(0, d.start) + t.substring(d.end)).trim();
    }
    t = t
        .replaceAll(RegExp(r'[?.!,;:]+$'), '')
        .replaceAll(RegExp(r'^(also|then|just|quickly|definitely|probably|maybe|go ahead and|try to)\s+', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+(for me|please|as well|too|okay|ok|right)$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    final words = _words(t);
    if (words.length < 2 || _vague.hasMatch(t)) return (null, null, null);
    if (t.length > 80) t = '${t.substring(0, 77).trimRight()}…';
    return ('${t[0].toUpperCase()}${t.substring(1)}', dueText, due);
  }

  static const _days = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];

  static DateTime? _dueDate(String text, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    DateTime plus(int n) => DateTime(today.year, today.month, today.day + n);
    if (text == 'today' || text == 'tonight' || text == 'eod' || text.contains('end of the day') || text == 'end of day') return today;
    if (text == 'tomorrow') return plus(1);
    if (text == 'eow' || text.contains('week') && text.startsWith('end')) return plus((DateTime.friday - today.weekday) % 7);
    if (text == 'next week') return plus(8 - today.weekday);
    final i = _days.indexOf(text);
    if (i < 0) return null;
    final diff = (i + 1 - today.weekday) % 7;
    return plus(diff == 0 ? 7 : diff);
  }

  // ── Summary ─────────────────────────────────────────────────────────────

  static const _stop = {
    'the', 'a', 'an', 'and', 'or', 'but', 'so', 'to', 'of', 'in', 'on', 'for', 'with', 'at', 'by', 'it', 'is', 'are', 'was', 'were',
    'be', 'been', 'this', 'that', 'these', 'those', 'i', 'you', 'we', 'they', 'he', 'she', 'my', 'our', 'your', 'their', 'me', 'us',
    'do', 'did', 'does', 'have', 'has', 'had', 'not', 'no', 'yes', 'yeah', 'ok', 'okay', 'just', 'like', 'um', 'uh', 'can',
    'will', "i'll", "we'll", "it's", "that's", "i'm", 'if', 'then', 'there', 'what', 'about', 'think', 'know', 'going', 'get', 'got',
    'really', 'right', 'well', 'also', 'from', 'as', 'all', 'one', 'would', 'could', 'should', 'more', 'some', 'very', 'thing', 'things',
  };

  /// Up to 4 sentences that share the most content words with the rest of the meeting.
  static List<String> _summary(List<String> sentences, {Set<String> exclude = const {}}) {
    final freq = <String, int>{};
    for (final s in sentences) {
      for (final w in _words(s).toSet()) {
        if (!_stop.contains(w) && w.length > 2) freq[w] = (freq[w] ?? 0) + 1;
      }
    }
    final scored = <(int, double)>[];
    for (var i = 0; i < sentences.length; i++) {
      final s = sentences[i];
      final ws = _words(s);
      if (exclude.contains(s) || ws.length < 6 || ws.length > 45 || s.trim().endsWith('?')) continue;
      final content = ws.where((w) => !_stop.contains(w) && w.length > 2).toSet();
      if (content.length < 3) continue;
      final score = content.fold<double>(0, (a, w) => a + (freq[w]! - 1)) / ws.length;
      scored.add((i, score));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    final n = sentences.length < 12 ? 2 : (sentences.length < 40 ? 3 : 4);
    final pick = scored.take(n).map((e) => e.$1).toList()..sort();
    return [for (final i in pick) sentences[i]];
  }
}
