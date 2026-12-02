import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../components/ui/kit.dart';

class StudentHistoryPage extends StatefulWidget {
  const StudentHistoryPage({super.key});

  @override
  State<StudentHistoryPage> createState() => _StudentHistoryPageState();
}

class _StudentHistoryPageState extends State<StudentHistoryPage> {
  final _db = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> _history;

  @override
  void initState() {
    super.initState();
    _history = _load();
  }

  bool _isMissingTableError(PostgrestException e) =>
      e.code == 'PGRST205' ||
      e.message.toLowerCase().contains('could not find the table');

  Future<List<Map<String, dynamic>>> _load() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) throw 'Sesi login berakhir, silakan login ulang';

    List<Map<String, dynamic>> quizAttempts;
    try {
      quizAttempts = List<Map<String, dynamic>>.from(
        await _db
          .from('quiz_attempts')
          .select('quiz_id, score, created_at')
          .eq('user_id', uid)
          .eq('completed', true)
      );
    } on PostgrestException catch (e) {
      if (!_isMissingTableError(e)) rethrow;
      quizAttempts = [];
    }

    final materialProgress = List<Map<String, dynamic>>.from(
      await _db
          .from('material_progress')
          .select('material_id, completed_at, created_at')
          .eq('user_id', uid)
          .eq('completed', true),
    );

    String idOf(dynamic value) => value?.toString() ?? '';
    final quizIds = quizAttempts
        .map((row) => idOf(row['quiz_id']))
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    final materialIds = materialProgress
        .map((row) => idOf(row['material_id']))
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    final quizzes = quizIds.isEmpty
        ? <Map<String, dynamic>>[]
        : List<Map<String, dynamic>>.from(
            await _db
                .from('quizzes')
                .select('id, title, course_id')
                .inFilter('id', quizIds),
          );
    final materials = materialIds.isEmpty
        ? <Map<String, dynamic>>[]
        : List<Map<String, dynamic>>.from(
            await _db
                .from('materials')
                .select('id, title, course_id')
                .inFilter('id', materialIds),
          );
    final courseIds = <String>{
      ...quizzes.map((row) => idOf(row['course_id'])),
      ...materials.map((row) => idOf(row['course_id'])),
    }..remove('');
    final courses = courseIds.isEmpty
        ? <Map<String, dynamic>>[]
        : List<Map<String, dynamic>>.from(
            await _db
                .from('courses')
                .select('id, title')
                .inFilter('id', courseIds.toList()),
          );

    final quizById = {for (final row in quizzes) idOf(row['id']): row};
    final materialById = {for (final row in materials) idOf(row['id']): row};
    final courseTitleById = {
      for (final row in courses) idOf(row['id']): idOf(row['title']),
    };
    final rows = <Map<String, dynamic>>[];

    for (final attempt in quizAttempts) {
      final quiz = quizById[idOf(attempt['quiz_id'])];
      if (quiz == null) continue;
      final courseId = idOf(quiz['course_id']);
      rows.add({
        'kind': 'quiz',
        'title': idOf(quiz['title']).isEmpty ? 'Quiz' : idOf(quiz['title']),
        'course_title': courseTitleById[courseId] ?? '-',
        'score': attempt['score'],
        'created_at': attempt['created_at'],
      });
    }

    for (final progress in materialProgress) {
      final material = materialById[idOf(progress['material_id'])];
      if (material == null) continue;
      final courseId = idOf(material['course_id']);
      rows.add({
        'kind': 'material',
        'title': idOf(material['title']).isEmpty
            ? 'Materi'
            : idOf(material['title']),
        'course_title': courseTitleById[courseId] ?? '-',
        'created_at': progress['completed_at'] ?? progress['created_at'],
      });
    }

    rows.sort((a, b) {
      final aDate = _date(a['created_at']);
      final bDate = _date(b['created_at']);
      if (aDate == null) return bDate == null ? 0 : 1;
      if (bDate == null) return -1;
      return bDate.compareTo(aDate);
    });
    return rows;
  }

  void _reload() {
    final next = _load();
    if (!mounted) return;
    setState(() {
      _history = next;
    });
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  DateTime? _date(dynamic raw) =>
      DateTime.tryParse(raw?.toString() ?? '')?.toLocal();

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Hari Ini';
    if (diff == 1) return 'Kemarin';
    return '${_two(d.day)} - ${_two(d.month)} - ${d.year}';
  }

  String _stamp(DateTime d) =>
      '${_two(d.day)} - ${_two(d.month)} - ${d.year} | ${_two(d.hour)}.${_two(d.minute)}';

  Widget _card(Map<String, dynamic> row, DateTime? date) {
    final isMaterial = row['kind'] == 'material';
    final courseTitle = row['course_title']?.toString() ?? '-';
    final title = row['title']?.toString() ?? '-';
    final activityTitle = isMaterial ? 'Materi: $title' : title;
    final score = row['score'];
    final totalPoints = row['total_points'];
    final scoreText = score is num && totalPoints is num
        ? '${score.round()}/${totalPoints.round()}'
        : score?.toString() ?? '-';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: EduCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    courseTitle,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(activityTitle, style: const TextStyle(fontSize: 8.5)),
                  const SizedBox(height: 4),
                  Text(
                    date == null ? '-' : _stamp(date),
                    style: const TextStyle(fontSize: 8),
                  ),
                ],
              ),
            ),
            if (!isMaterial)
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Ui.greenSoft,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: FittedBox(
                  child: Text(
                    scoreText,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Ui.greenDark,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildGroups(List<Map<String, dynamic>> rows) {
    final widgets = <Widget>[];
    String? lastLabel;
    for (final row in rows) {
      final d = _date(row['created_at']);
      final label = d == null ? '-' : _dayLabel(d);
      if (label != lastLabel) {
        widgets.add(Text(label, style: const TextStyle(fontSize: 10)));
        widgets.add(const SizedBox(height: 8));
        lastLabel = label;
      }
      widgets.add(_card(row, d));
    }
    return widgets;
  }

  @override
  Widget build(BuildContext context) => EduScaffold(
    bottom: const EduBottomNav(role: 'student', current: 2),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        const Text(
          'History',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _history,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              );
            }
            if (snapshot.hasError) {
              return Column(
                children: [
                  const Text('History belum dapat dimuat.'),
                  TextButton(
                    onPressed: _reload,
                    child: const Text('Coba lagi'),
                  ),
                ],
              );
            }
            final rows = snapshot.data ?? [];
            if (rows.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Belum ada riwayat materi atau quiz.',
                  style: TextStyle(fontSize: 10, color: Ui.muted),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _buildGroups(rows),
            );
          },
        ),
      ],
    ),
  );
}
