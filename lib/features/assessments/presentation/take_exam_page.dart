import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_response.dart';
import '../../../core/theme/colors.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../data/exams_repository.dart';

/// Guides a mentee through readiness confirmation -> MCQ exam -> score summary.
/// Never displays answer keys; checks Post-Exam against admin passing threshold.
class TakeExamPage extends ConsumerStatefulWidget {
  const TakeExamPage({
    super.key,
    required this.stage,
    required this.cycleId,
    required this.thematicAreaId,
    required this.courseName,
    this.examId,
    this.initialPaper,
  });

  final String stage; // 'PRE_TEST' | 'POST_TEST'
  final int cycleId;
  final int thematicAreaId;
  final String courseName;
  final int? examId;
  final ExamPaper? initialPaper;

  @override
  ConsumerState<TakeExamPage> createState() => _TakeExamPageState();
}

class _TakeExamPageState extends ConsumerState<TakeExamPage> {
  ExamPaper? _paper;
  int? _attemptId;
  int _remainingSeconds = 0;
  Timer? _countdownTimer;
  bool _loading = true;
  bool _confirmed = false;
  bool _submitting = false;
  String? _error;
  final Map<int, int> _answers = {};
  final Map<int, int> _revisions = {};
  ExamResult? _result;
  double? _passingThreshold;

  bool get _isPre => widget.stage == 'PRE_TEST';
  String get _stageLabel => _isPre ? 'Pre-Exam' : 'Post-Exam';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _startTimer(int seconds) {
    _countdownTimer?.cancel();
    if (seconds <= 0) return;
    _remainingSeconds = seconds;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        t.cancel();
        setState(() => _remainingSeconds = 0);
        return;
      }
      setState(() => _remainingSeconds--);
    });
  }

  String _formatRemaining(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(examsRepositoryProvider);
      final knownExamId = widget.examId ?? widget.initialPaper?.id;
      final paper = widget.initialPaper ??
          (knownExamId == null
              ? await repo.fetchQuestions(
                  stage: widget.stage,
                  cycleId: widget.cycleId,
                  thematicAreaId: widget.thematicAreaId,
                )
              : null);
      final checkExamId = paper?.id ?? knownExamId;
      final existingResults =
          checkExamId != null && widget.initialPaper == null
              ? await repo.fetchMyResults(checkExamId)
              : const <ExamResult>[];
      ExamResult? alreadySubmitted;
      for (final r in existingResults) {
        if (r.stage == widget.stage) {
          alreadySubmitted = r;
          break;
        }
      }
      final threshold = _isPre
          ? null
          : await repo.getPassingThreshold(
              widget.thematicAreaId,
              cycleId: widget.cycleId,
            );
      if (!mounted) return;
      setState(() {
        _paper = paper;
        _result = alreadySubmitted;
        _passingThreshold = threshold;
        _loading = false;
        if (paper == null && knownExamId == null && alreadySubmitted == null) {
          _error = '$_stageLabel is not available right now.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ApiException ? e.error.message : '$e';
      });
    }
  }

  Future<void> _submit() async {
    final paper = _paper;
    if (paper == null) return;
    if (_answers.length < paper.questions.length) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please answer all questions before submitting.'),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final repo = ref.read(examsRepositoryProvider);
      final res = _attemptId != null
          ? await repo.submitAttempt(paper.id, _attemptId!)
          : await repo.submitExam(
              paper.id,
              stage: widget.stage,
              answersByQuestionId: _answers,
            );
      _countdownTimer?.cancel();
      ref.invalidate(examsListProvider);
      ref.invalidate(myExamResultsProvider(paper.id));
      if (!mounted) return;
      setState(() {
        _result = res;
        _submitting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      final msg = e is ApiException ? e.error.message : '$e';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    final canPopDirectly = !_confirmed;

    return PopScope(
      canPop: canPopDirectly,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_result != null) {
          Navigator.of(context).pop(true);
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Please complete and submit your $_stageLabel before leaving.'),
          ),
        );
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          automaticallyImplyLeading: !_confirmed || _result != null,
          leading: _result != null
              ? IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => Navigator.of(context).pop(true),
                )
              : null,
          title: Text('${widget.courseName} • $_stageLabel'),
          actions: [
            if (_confirmed && _result == null && _remainingSeconds > 0)
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _remainingSeconds <= 60
                          ? Colors.red.withValues(alpha: 0.14)
                          : AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _formatRemaining(_remainingSeconds),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: _remainingSeconds <= 60
                            ? Colors.red.shade700
                            : AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.info_outline,
                            size: 48, color: Colors.orange),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(false),
                          child: const Text('Go Back'),
                        ),
                      ],
                    ),
                  ),
                )
              : _result != null
                  ? _buildResultView(context, _result!, muted)
                  : !_confirmed
                      ? _buildConfirmView(
                          context,
                          _paper ??
                              ExamPaper(
                                id: widget.examId ?? 0,
                                title: '${widget.courseName} $_stageLabel',
                                stage: widget.stage,
                                cycleId: widget.cycleId,
                                thematicAreaId: widget.thematicAreaId,
                                totalQuestions: 0,
                                totalMarks: 0,
                                questions: const [],
                              ),
                          muted,
                        )
                      : _buildQuestionsView(context, _paper!, muted),
      ),
    );
  }

  Future<void> _confirmAndStartExam(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text('Confirm Start $_stageLabel'),
        content: Text(
          'Once you start your $_stageLabel, you cannot leave until you submit all answers and see your result. Are you sure you are ready?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Yes, Start $_stageLabel'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final targetExamId = _paper?.id ?? widget.examId;
    if (targetExamId != null && targetExamId > 0) {
      setState(() => _loading = true);
      try {
        final session = await ref
            .read(examsRepositoryProvider)
            .startOrResumeAttempt(targetExamId, stage: widget.stage);
        if (!mounted) return;
        setState(() {
          _attemptId = session.attemptId;
          if (session.paper.questions.isNotEmpty) {
            _paper = session.paper;
          }
          _answers.addAll(session.savedAnswers);
          _revisions.addAll(session.revisions);
          _result = session.result;
          _loading = false;
          _confirmed = true;
        });
        _startTimer(session.remainingSeconds);
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = e is ApiException ? e.error.message : '$e';
        });
      }
      return;
    }
    setState(() => _confirmed = true);
  }

  Future<void> _selectOption(int questionId, int optionId) async {
    setState(() => _answers[questionId] = optionId);
    final attemptId = _attemptId;
    final examId = _paper?.id ?? widget.examId;
    if (attemptId == null || examId == null || examId <= 0) return;
    try {
      final rev = await ref.read(examsRepositoryProvider).saveAttemptAnswer(
            examId,
            attemptId,
            questionId: questionId,
            optionId: optionId,
            expectedRevision: _revisions[questionId] ?? 0,
          );
      if (mounted) _revisions[questionId] = rev;
    } catch (_) {}
  }

  Widget _buildConfirmView(BuildContext context, ExamPaper paper, Color muted) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: AppCard(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.quiz_outlined,
                    size: 36, color: AppColors.primary),
              ),
              const SizedBox(height: 16),
              Text(
                'Are you ready to take your $_stageLabel?',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                paper.title,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: muted),
              ),
              const SizedBox(height: 14),
              Text(
                '${paper.totalQuestions} questions • ${paper.totalMarks.round()} marks\n'
                '${_isPre ? 'Completing the Pre-Exam unlocks the Participant Manual and notifies your mentor.' : 'Your score will be checked against the passing rule and shared with your mentor.'}',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: muted, height: 1.4),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: 'Not Now',
                      variant: AppButtonVariant.secondary,
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppButton(
                      label: 'Start $_stageLabel',
                      onPressed: () => _confirmAndStartExam(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuestionsView(
      BuildContext context, ExamPaper paper, Color muted) {
    return Column(
      children: [
        LinearProgressIndicator(
          value: paper.questions.isEmpty
              ? 0
              : _answers.length / paper.questions.length,
          minHeight: 4,
          backgroundColor: AppColors.primary.withValues(alpha: 0.12),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: paper.questions.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, idx) {
              final q = paper.questions[idx];
              final selected = _answers[q.id];
              return AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Q${idx + 1}. ${q.text}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 14.5),
                    ),
                    const SizedBox(height: 10),
                    for (final opt in q.options)
                      InkWell(
                        onTap: () => _selectOption(q.id, opt.id),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 9),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color: selected == opt.id
                                ? AppColors.primary.withValues(alpha: 0.12)
                                : null,
                            border: Border.all(
                              color: selected == opt.id
                                  ? AppColors.primary
                                  : Colors.grey.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(
                                '${opt.label}. ',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: selected == opt.id
                                      ? AppColors.primary
                                      : muted,
                                ),
                              ),
                              Expanded(child: Text(opt.text)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: AppButton(
              label: _submitting ? 'Submitting...' : 'Submit $_stageLabel',
              onPressed: _submitting ? null : _submit,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResultView(
      BuildContext context, ExamResult result, Color muted) {
    final passed = _passingThreshold == null
        ? null
        : result.percentage >= _passingThreshold!;
    final color = passed == false ? Colors.orange.shade700 : AppColors.primary;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: AppCard(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                passed == false
                    ? Icons.info_outline_rounded
                    : Icons.check_circle_outline_rounded,
                size: 54,
                color: color,
              ),
              const SizedBox(height: 14),
              Text(
                '$_stageLabel Completed',
                style:
                    const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Text(
                '${result.earnedMarks.round()} / ${result.totalMarks.round()}  (${result.percentage.round()}%)',
                style: TextStyle(
                    fontSize: 26, fontWeight: FontWeight.bold, color: color),
              ),
              if (passed != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    passed
                        ? 'Passed (Rule: ${_passingThreshold!.round()}%+)'
                        : 'Did Not Pass (Rule: ${_passingThreshold!.round()}%+)',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, color: color, fontSize: 12.5),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                _isPre
                    ? 'Your mentor has been notified so she can grant your modules and resources. The Participant Manual is now unlocked.'
                    : 'Your Post-Exam result has been recorded and shared with your mentor.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: muted, height: 1.4),
              ),
              const SizedBox(height: 22),
              AppButton(
                label: 'Continue',
                onPressed: () => Navigator.of(context).pop(true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
