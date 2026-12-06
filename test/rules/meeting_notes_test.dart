import 'package:flutter_test/flutter_test.dart';
import 'package:prody/core/rules/meeting_notes.dart';

// Wednesday 3 Dec 2025.
final now = DateTime(2025, 12, 3, 15);

const plain = '''
Rhea: Thanks for joining. Today we need to settle the onboarding redesign and the launch date.
Akash: The new onboarding flow tested well with five users last week. Most people finished setup in under two minutes.
Rhea: Great. The main problem was the blocking permission screen, people did not understand why we need accessibility.
Akash: I'll rewrite the permission screen copy by Friday.
Rhea: We decided to launch the onboarding redesign on the 15th.
Rhea: Can you send the test recordings to the design team?
Akash: Sure, I can do that tomorrow.
Rhea: We also need to update the screenshots in the store listing.
Akash: Is the analytics dashboard ready?
Rhea: Not yet. The onboarding redesign test results will go into the launch review with the permission screen changes.
''';

void main() {
  group('MeetingNotesMaker', () {
    final notes = MeetingNotesMaker.make(plain, me: 'Akash', now: now);

    test('speakers and their share', () {
      expect(notes.speakers.keys.toSet(), {'Rhea', 'Akash'});
      expect(notes.speakers.values.fold<double>(0, (a, b) => a + b), closeTo(1, 0.001));
    });

    test('decisions', () {
      expect(notes.decisions, ['We decided to launch the onboarding redesign on the 15th.']);
    });

    test('action items with owner and due day', () {
      final titles = notes.actions.map((a) => a.title).toList();
      expect(titles, contains('Rewrite the permission screen copy'));
      expect(titles, contains('Send the test recordings to the design team'));
      expect(titles, contains('Update the screenshots in the store listing'));

      final rewrite = notes.actions.firstWhere((a) => a.title.startsWith('Rewrite'));
      expect(rewrite.owner, 'Akash');
      expect(rewrite.mine, isTrue, reason: 'Akash is me');
      expect(rewrite.dueText, 'friday');
      expect(rewrite.due, DateTime(2025, 12, 5));

      final send = notes.actions.firstWhere((a) => a.title.startsWith('Send'));
      expect(send.owner, 'Akash', reason: 'asked of the next speaker');
      expect(send.mine, isTrue);

      // A plain question is not an action item.
      expect(titles.any((t) => t.toLowerCase().contains('analytics')), isFalse);
    });

    test('summary picks central sentences, not the actions or decisions', () {
      expect(notes.summary, isNotEmpty);
      expect(notes.summary.length, lessThanOrEqualTo(3));
      for (final s in notes.summary) {
        expect(notes.decisions, isNot(contains(s)));
        expect(s.endsWith('?'), isFalse);
      }
      expect(notes.summary.any((s) => s.contains('onboarding')), isTrue);
    });

    test('reads WebVTT from Zoom/Teams with voice tags', () {
      const vtt = '''WEBVTT

1
00:00:01.000 --> 00:00:04.000
<v Rhea Shah>Let's go with the blue theme for launch.</v>

2
00:00:04.500 --> 00:00:08.000
<v Akash>OK, I will update the colour tokens before Monday.</v>
''';
      final n = MeetingNotesMaker.make(vtt, me: 'Akash', now: now);
      expect(n.speakers.keys, containsAll(['Rhea Shah', 'Akash']));
      expect(n.decisions.single, contains('blue theme'));
      final a = n.actions.single;
      expect(a.title, 'Update the colour tokens');
      expect(a.due, DateTime(2025, 12, 8));
    });

    test('lines without speakers still work, and vague promises are skipped', () {
      final n = MeetingNotesMaker.make("I'll think about it. I'll book the venue for the offsite next week.", now: now);
      expect(n.actions.map((a) => a.title), ['Book the venue for the offsite']);
      expect(n.actions.single.mine, isTrue, reason: 'no speakers: assume it is you');
      expect(n.actions.single.due, DateTime(2025, 12, 8));
    });
  });
}
