import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_button_row.dart';
import '../../../../core/widgets/app_card.dart';
import '../../mentor/mentees/data/module_access_repository.dart';
import '../../messaging/data/messaging_providers.dart';
import '../assessments_repository.dart';

enum _OsceRating {
  poor('Poor', 'POOR', 'needs_improvement'),
  satisfactory('Satisfactory', 'SATISFACTORY', 'performed_correctly'),
  good('Good', 'GOOD', 'performed_correctly'),
  veryGood('Very Good', 'VERY_GOOD', 'performed_correctly'),
  excellent('Excellent', 'EXCELLENT', 'performed_correctly'),
  na('N/A', null, 'not_applicable');

  const _OsceRating(this.label, this.apiRating, this.status);
  final String label;
  final String? apiRating;
  final String status;

  bool get isSatisfactory =>
      this == _OsceRating.satisfactory ||
      this == _OsceRating.good ||
      this == _OsceRating.veryGood ||
      this == _OsceRating.excellent ||
      this == _OsceRating.na;
}

class ConductAssessmentPage extends ConsumerStatefulWidget {
  const ConductAssessmentPage({
    super.key,
    required this.menteeId,
    required this.menteeName,
    this.facilityId,
    this.cycleId,
    this.thematicAreaId,
    this.initialChecklistId,
    this.initialModuleId,
    this.initialModuleTitle,
    this.existingAssessment,
    this.isReadOnly = false,
  });

  final int menteeId;
  final String menteeName;
  final int? facilityId;
  final int? cycleId;
  final int? thematicAreaId;
  final int? initialChecklistId;
  final int? initialModuleId;
  final String? initialModuleTitle;
  final Assessment? existingAssessment;
  final bool isReadOnly;

  @override
  ConsumerState<ConductAssessmentPage> createState() => _ConductAssessmentPageState();
}

class _ConductAssessmentPageState extends ConsumerState<ConductAssessmentPage> {
  late String _selectedArea = kAssessmentAreas.first;
  int? _selectedAreaId;
  int? _selectedModuleId;
  String? _selectedModuleTitle;

  final Map<String, _OsceRating?> _ratings = {};
  final Map<String, TextEditingController> _noteControllers = {};
  final Set<String> _expandedNotes = {};
  int? _practicalScore;

  final TextEditingController _feedbackController = TextEditingController();

  bool _saving = false;
  bool _loadingChecklist = false;
  String? _selectedChecklistTitle;
  List<Map<String, dynamic>> _cycleThematicAreas = [];
  List<Map<String, dynamic>> _publishedChecklists = [];
  int? _selectedChecklistId;
  int? _checklistModuleId;
  final Map<String, int> _itemIdsByLabel = {};
  final Set<String> _criticalLabels = {};

  bool get _isLockedSelection => widget.initialChecklistId != null;
  bool get _readOnly =>
      widget.isReadOnly || widget.existingAssessment?.isFinalized == true;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingAssessment;
    _selectedAreaId = existing?.thematicAreaId ?? widget.thematicAreaId;
    _selectedModuleId = widget.initialModuleId;
    _selectedModuleTitle = widget.initialModuleTitle;
    _selectedChecklistId = widget.initialChecklistId;
    if (existing != null) {
      if (kAssessmentAreas.contains(existing.area)) {
        _selectedArea = existing.area;
      }
      for (final item in existing.checklistItems) {
        _ratings[item.item] = item.checked ? _OsceRating.good : null;
      }
      if (existing.aggregateScore != null && existing.aggregateScore! > 0) {
        _practicalScore = (existing.aggregateScore! / 20.0).round().clamp(1, 5);
      }
      _feedbackController.text = existing.feedback;
    } else {
      _loadingChecklist = true;
    }
    _loadThematicAreas();
    _loadChecklistsForArea(_selectedAreaId);
  }

  @override
  void dispose() {
    _feedbackController.dispose();
    for (final c in _noteControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadThematicAreas() async {
    final cycleId = widget.cycleId != null && widget.cycleId! > 0 ? widget.cycleId! : 1;
    try {
      final repo = ref.read(assessmentsRepositoryProvider);
      final areas = await repo.getThematicAreasForCycle(cycleId);
      if (mounted && areas.isNotEmpty) {
        setState(() {
          _cycleThematicAreas = areas;
          if (_selectedAreaId != null) {
            final match = areas.firstWhere(
              (a) => a['id'] == _selectedAreaId,
              orElse: () => areas.first,
            );
            _selectedArea = (match['name'] ?? match['code'] ?? _selectedArea).toString();
          } else {
            _selectedAreaId = (areas.first['id'] as num?)?.toInt();
            _selectedArea = (areas.first['name'] ?? areas.first['code'] ?? _selectedArea).toString();
          }
        });
        _loadChecklistsForArea(_selectedAreaId);
      }
    } catch (_) {
      // Static fallback
    }
  }

  Future<void> _loadChecklistsForArea(int? areaId) async {
    try {
      final repo = ref.read(assessmentsRepositoryProvider);
      final list = await repo.getPublishedChecklists(thematicAreaId: areaId);
      if (!mounted) return;
      setState(() {
        _publishedChecklists = list;
        if (_selectedChecklistId == null ||
            !list.any((c) => (c['id'] as num?)?.toInt() == _selectedChecklistId)) {
          _selectedChecklistId = list.isNotEmpty
              ? (list.first['id'] as num?)?.toInt()
              : null;
        }
        final matched = list.where(
          (c) => (c['id'] as num?)?.toInt() == _selectedChecklistId,
        );
        if (matched.isNotEmpty) {
          final c = matched.first;
          _selectedChecklistTitle =
              (c['title'] ?? c['name'] ?? '').toString().trim();
        }
      });
      if (_selectedChecklistId != null) {
        await _loadChecklistItems(_selectedChecklistId!);
      } else if (mounted) {
        setState(() => _loadingChecklist = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loadingChecklist = false);
    }
  }

  Future<void> _loadChecklistItems(int checklistId) async {
    if (mounted) setState(() => _loadingChecklist = true);
    try {
      final detail = await ref
          .read(assessmentsRepositoryProvider)
          .getPracticalChecklistById(checklistId);
      final nested = detail?['checklist'] is Map
          ? Map<String, dynamic>.from(detail!['checklist'] as Map)
          : null;
      final rawItems = detail?['items'] ??
          detail?['checklistItems'] ??
          detail?['checklist_items'] ??
          detail?['steps'] ??
          detail?['criteria'] ??
          nested?['items'] ??
          nested?['checklistItems'] ??
          nested?['checklist_items'] ??
          nested?['steps'] ??
          nested?['criteria'];
      debugPrint(
          '[CHECKLIST_DETAIL] id=$checklistId keys=${detail?.keys.toList()} rawItems=${rawItems is List ? rawItems.length : rawItems?.runtimeType} first=${rawItems is List && rawItems.isNotEmpty ? rawItems.first : null}');
      final titleFromDetail = (detail?['title'] ??
              detail?['name'] ??
              nested?['title'] ??
              nested?['name'] ??
              '')
          .toString()
          .trim();
      final checklistMod = detail?['module'] is Map
          ? detail!['module'] as Map
          : (nested?['module'] is Map ? nested!['module'] as Map : null);
      final modIdFromDetail = ((detail?['module_id'] ??
              detail?['moduleId'] ??
              checklistMod?['id'] ??
              nested?['module_id'] ??
              nested?['moduleId']) as num?)
          ?.toInt();
      if (!mounted) return;
      if (rawItems is! List || rawItems.isEmpty) {
        setState(() {
          _loadingChecklist = false;
          _checklistModuleId = modIdFromDetail;
          if (titleFromDetail.isNotEmpty) {
            _selectedChecklistTitle = titleFromDetail;
          }
        });
        return;
      }
      final next = <String, _OsceRating?>{};
      final ids = <String, int>{};
      final critical = <String>{};
      for (final raw in rawItems) {
        if (raw is String) {
          final label = raw.trim();
          if (label.isNotEmpty) next[label] = _ratings[label];
          continue;
        }
        if (raw is! Map) continue;
        final label = (raw['item_text'] ??
                raw['itemText'] ??
                raw['title'] ??
                raw['description'] ??
                raw['text'] ??
                raw['item'] ??
                raw['label'] ??
                raw['step'] ??
                raw['name'] ??
                raw['criterion'] ??
                raw['criteria'] ??
                raw['prompt'] ??
                raw['question'] ??
                raw['content'] ??
                raw['stepText'] ??
                raw['step_text'] ??
                raw['stepTitle'] ??
                raw['step_title'] ??
                '')
            .toString()
            .trim();
        if (label.isEmpty) continue;
        final id = ((raw['id'] ??
                raw['item_id'] ??
                raw['checklist_item_id']) as num?)
            ?.toInt();
        if (id != null) ids[label] = id;
        if (raw['is_critical'] == true || raw['isCritical'] == true) {
          critical.add(label);
        }
        next[label] = _ratings[label];
      }
      if (!mounted) return;
      setState(() {
        _loadingChecklist = false;
        _checklistModuleId = modIdFromDetail;
        if (titleFromDetail.isNotEmpty) {
          _selectedChecklistTitle = titleFromDetail;
        }
        if (next.isNotEmpty) {
          _itemIdsByLabel
            ..clear()
            ..addAll(ids);
          _criticalLabels
            ..clear()
            ..addAll(critical);
          _ratings
            ..clear()
            ..addAll(next);
        }
      });
    } catch (_) {
      if (mounted) setState(() => _loadingChecklist = false);
    }
  }

  Future<void> _submitEvaluation({required bool finalizeSignOff}) async {
    final missingNaNotes = <String>[
      for (final e in _ratings.entries)
        if (e.value == _OsceRating.na &&
            (_noteControllers[e.key]?.text.trim().isEmpty ?? true))
          e.key,
    ];
    if (missingNaNotes.isNotEmpty) {
      setState(() => _expandedNotes.addAll(missingNaNotes));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a reason note for every step marked N/A.'),
        ),
      );
      return;
    }

    if (finalizeSignOff &&
        _ratings.isNotEmpty &&
        _ratings.values.any((r) => r == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please rate all checklist steps before signing off.'),
        ),
      );
      return;
    }

    if (finalizeSignOff) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Confirm Competency Sign-off'),
          content: Text(
            'Are you sure you want to finalize and sign off this evaluation for ${widget.menteeName}?\n\n'
            'This action permanently records the clinical competency sign-off.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Review again'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Confirm & Sign-off'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    setState(() => _saving = true);

    try {
      final mentorId = await ref.read(currentUserIdProvider.future) ?? 0;
      final facilityId = widget.facilityId ?? 1;
      final cycleId = widget.cycleId ?? 1;

      final checklistList = _ratings.entries
          .map((e) => AssessmentChecklistItem(
                item: e.key,
                checked: e.value?.isSatisfactory ?? false,
              ))
          .toList();

      final rawFeedback = _feedbackController.text.trim();
      final prefixParts = <String>[
        if (_selectedModuleTitle != null &&
            _selectedModuleTitle!.isNotEmpty &&
            !rawFeedback.contains('Module: $_selectedModuleTitle'))
          'Module: $_selectedModuleTitle',
        if (_selectedChecklistId != null &&
            !rawFeedback.contains('#$_selectedChecklistId'))
          'Checklist: ${_selectedChecklistTitle ?? 'OSCE'} (#$_selectedChecklistId)',
      ];
      final prefix = prefixParts.join(' • ');
      final fullFeedback = prefix.isEmpty
          ? rawFeedback
          : (rawFeedback.isEmpty ? prefix : '$prefix\n$rawFeedback');

      var saved = await ref.read(assessmentsRepositoryProvider).conductEvaluation(
            existingAssessmentId: widget.existingAssessment?.id,
            menteeId: widget.menteeId,
            menteeName: widget.menteeName,
            mentorId: mentorId,
            facilityId: facilityId,
            cycleId: cycleId,
            thematicAreaId: _selectedAreaId,
            thematicAreaName: _selectedArea,
            prerequisitesMet: true,
            criteriaScores: const [],
            checklistItems: checklistList,
            theoryScore: null,
            feedback: fullFeedback,
            finalizeSignOff: _selectedChecklistId != null && _itemIdsByLabel.isNotEmpty
                ? false
                : finalizeSignOff,
          );

      if (_selectedChecklistId != null && _itemIdsByLabel.isNotEmpty) {
        final responses = <Map<String, dynamic>>[
          for (final e in _ratings.entries)
            if (_itemIdsByLabel.containsKey(e.key) && e.value != null)
              () {
                final rating = e.value!;
                final note = _noteControllers[e.key]?.text.trim() ?? '';
                return <String, dynamic>{
                  'checklist_item_id': _itemIdsByLabel[e.key],
                  if (rating.apiRating != null) 'rating': rating.apiRating,
                  'status': rating.status,
                  if (note.isNotEmpty) 'comment': note,
                  if (rating == _OsceRating.na && note.isNotEmpty)
                    'not_applicable_reason': note,
                };
              }(),
        ];
        if (responses.isNotEmpty) {
          saved = await ref.read(assessmentsRepositoryProvider).submitPracticalEvaluation(
                saved.id,
                checklistId: _selectedChecklistId,
                moduleId: _checklistModuleId,
                responses: responses,
                submit: finalizeSignOff,
                notes: fullFeedback,
              );
        }
      }

      ref.invalidate(assessmentsProvider(widget.menteeId));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              finalizeSignOff
                  ? 'Competency evaluation signed off & finalized!'
                  : 'Draft assessment saved successfully.',
            ),
            backgroundColor: finalizeSignOff ? Colors.green.shade700 : null,
          ),
        );
        Navigator.of(context).pop(saved);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not save assessment: $e'),
          backgroundColor: AppColors.destructive,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allModules =
        ref.watch(mentorAvailableModulesProvider).value ?? const <ModuleItem>[];
    final areaModules = [
      for (final m in allModules)
        if (_selectedAreaId == null || m.thematicAreaId == _selectedAreaId) m,
    ];
    final effectiveModuleId = areaModules.any((m) => m.id == _selectedModuleId)
        ? _selectedModuleId
        : (areaModules.isNotEmpty ? areaModules.first.id : null);
    if (effectiveModuleId != null && _selectedModuleTitle == null) {
      final m = areaModules.firstWhere((e) => e.id == effectiveModuleId);
      _selectedModuleId = m.id;
      _selectedModuleTitle = m.title;
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Conduct Evaluation'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Header Card
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                  child: Text(
                    widget.menteeName.isNotEmpty ? widget.menteeName[0].toUpperCase() : 'M',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.menteeName,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Text(
                        'Formal Clinical Competency Evaluation',
                        style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${_ratings.values.where((r) => r != null).length}/${_ratings.length} evaluated',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (_isLockedSelection) ...[
            _buildSectionHeader(context, 'Assessment Details'),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _readOnlyRow(context, 'Thematic Area', _selectedArea),
                  if (_selectedModuleTitle != null &&
                      _selectedModuleTitle!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _readOnlyRow(context, 'Module', _selectedModuleTitle!),
                  ],
                  if (_selectedChecklistTitle != null &&
                      _selectedChecklistTitle!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _readOnlyRow(
                        context, 'Checklist', _selectedChecklistTitle!),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
          ] else ...[
            // Thematic Area Selection
            _buildSectionHeader(context, 'Thematic Area'),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.all(12),
              child: _cycleThematicAreas.isNotEmpty
                  ? DropdownButtonFormField<int>(
                      initialValue: _selectedAreaId ??
                          (_cycleThematicAreas.first['id'] as num).toInt(),
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Clinical Thematic Area',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final a in _cycleThematicAreas)
                          DropdownMenuItem<int>(
                            value: (a['id'] as num).toInt(),
                            child: Text((a['name'] ??
                                    a['code'] ??
                                    'Area #${a['id']}')
                                .toString()),
                          ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _selectedAreaId = val;
                            _selectedModuleId = null;
                            _selectedModuleTitle = null;
                            final match = _cycleThematicAreas
                                .firstWhere((a) => a['id'] == val);
                            _selectedArea =
                                (match['name'] ?? match['code'] ?? '')
                                    .toString();
                          });
                          _loadChecklistsForArea(val);
                        }
                      },
                    )
                  : DropdownButtonFormField<String>(
                      initialValue: kAssessmentAreas.contains(_selectedArea)
                          ? _selectedArea
                          : kAssessmentAreas.first,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Thematic Area',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final a in kAssessmentAreas)
                          DropdownMenuItem(value: a, child: Text(a)),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedArea = val);
                      },
                    ),
            ),
            const SizedBox(height: 16),

            // Module Selection
            if (areaModules.isNotEmpty) ...[
              _buildSectionHeader(context, 'Module'),
              const SizedBox(height: 8),
              AppCard(
                padding: const EdgeInsets.all(12),
                child: DropdownButtonFormField<int>(
                  initialValue: effectiveModuleId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Module',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final m in areaModules)
                      DropdownMenuItem<int>(
                        value: m.id,
                        child: Text(m.title, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (val) {
                    if (val == null) return;
                    final m = areaModules.firstWhere((e) => e.id == val);
                    setState(() {
                      _selectedModuleId = m.id;
                      _selectedModuleTitle = m.title;
                    });
                  },
                ),
              ),
              const SizedBox(height: 16),
            ] else
              const SizedBox(height: 4),

            // Practical OSCE Checklist / Topic Selection
            if (_publishedChecklists.isNotEmpty) ...[
              _buildSectionHeader(context, 'Practical Checklist / Topic'),
              const SizedBox(height: 8),
              AppCard(
                padding: const EdgeInsets.all(12),
                child: DropdownButtonFormField<int>(
                  initialValue: _publishedChecklists.any(
                          (c) => (c['id'] as num?)?.toInt() == _selectedChecklistId)
                      ? _selectedChecklistId
                      : (_publishedChecklists.first['id'] as num?)?.toInt(),
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Topic / OSCE Checklist',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final c in _publishedChecklists)
                      if (c['id'] != null)
                        DropdownMenuItem<int>(
                          value: (c['id'] as num).toInt(),
                          child: Text(
                            [
                              if ((c['procedure'] ?? '')
                                  .toString()
                                  .trim()
                                  .isNotEmpty)
                                c['procedure'].toString().trim(),
                              if ((c['title'] ?? '')
                                  .toString()
                                  .trim()
                                  .isNotEmpty)
                                c['title'].toString().trim(),
                            ].join(' — '),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                  ],
                  onChanged: (val) {
                    if (val == null) return;
                    setState(() => _selectedChecklistId = val);
                    _loadChecklistItems(val);
                  },
                ),
              ),
              const SizedBox(height: 20),
            ],
          ],

          // Procedural Checklist Section (6-level OSCE rating pills + per-step notes)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: _buildSectionHeader(
                  context,
                  _selectedChecklistTitle ?? 'Procedural Checklist',
                ),
              ),
              Text(
                'Evaluated: ${_ratings.values.where((r) => r != null).length} / ${_ratings.length}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loadingChecklist && _ratings.isEmpty)
            const AppCard(
              padding: EdgeInsets.all(16),
              child: Center(child: LinearProgressIndicator()),
            )
          else if (_ratings.isEmpty)
            const AppCard(
              padding: EdgeInsets.all(14),
              child: Text(
                'No checklist items found for this practical assessment.',
                style: TextStyle(fontSize: 13),
              ),
            )
          else ...[
            for (var i = 0; i < _ratings.length; i++) ...[
              _buildChecklistStepCard(
                context,
                index: i + 1,
                item: _ratings.keys.elementAt(i),
              ),
              const SizedBox(height: 10),
            ],
          ],
          const SizedBox(height: 10),

          // Practical Result (1-5)
          _buildSectionHeader(context, 'Practical Result (1-5)'),
          const SizedBox(height: 8),
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Calculated automatically by the system from the checklist ratings.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (var score = 1; score <= 5; score++) ...[
                      Expanded(
                        child: Container(
                          height: 42,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _practicalScore == score
                                ? AppColors.primary
                                : theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _practicalScore == score
                                  ? AppColors.primary
                                  : theme.dividerColor,
                            ),
                          ),
                          child: Text(
                            '$score',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _practicalScore == score
                                  ? Colors.white
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      if (score < 5) const SizedBox(width: 8),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '1: Needs Support',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      '3: Competent',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      '5: Mastery',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Mentor Observations & Feedback
          _buildSectionHeader(context, 'Mentor Feedback & Clinical Recommendations'),
          const SizedBox(height: 8),
          AppCard(
            padding: const EdgeInsets.all(14),
            child: TextField(
              controller: _feedbackController,
              readOnly: _readOnly,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Provide specific feedback, strengths observed, and areas for clinical improvement...',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 24),

          if (_readOnly)
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(Icons.lock_outline, color: AppColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'This practical assessment is finalized or its cycle has ended and can no longer be edited.',
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            // Action Buttons
          AppButtonRow(
            secondary: AppButton(
              label: 'Save Draft',
              variant: AppButtonVariant.secondary,
              onPressed: _saving ? null : () => _submitEvaluation(finalizeSignOff: false),
            ),
            primary: AppButton(
              label: _saving ? 'Processing...' : 'Sign-off & Finalize',
              variant: AppButtonVariant.primary,
              onPressed: _saving ? null : () => _submitEvaluation(finalizeSignOff: true),
            ),
          ),
            const SizedBox(height: 30),
          ],
        ],
      ),
    );
  }

  Widget _buildChecklistStepCard(
    BuildContext context, {
    required int index,
    required String item,
  }) {
    final theme = Theme.of(context);
    final selected = _ratings[item];
    final isCritical = _criticalLabels.contains(item);
    final noteCtrl = _noteControllers[item];
    final showNote =
        _expandedNotes.contains(item) || (noteCtrl?.text.isNotEmpty ?? false);

    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$index',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (isCritical) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Critical',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.red.shade700,
                    ),
                  ),
                ),
              ],
              if (!_readOnly || showNote) ...[
                const SizedBox(width: 4),
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: _readOnly
                      ? null
                      : () {
                          _noteControllers.putIfAbsent(
                            item,
                            () => TextEditingController(),
                          );
                          setState(() {
                            if (_expandedNotes.contains(item)) {
                              _expandedNotes.remove(item);
                            } else {
                              _expandedNotes.add(item);
                            }
                          });
                        },
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      showNote ? 'Note' : '+ Note',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in _OsceRating.values)
                _ratingPill(context, item, r, selected == r),
            ],
          ),
          if (showNote) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _noteControllers.putIfAbsent(
                item,
                () => TextEditingController(),
              ),
              readOnly: _readOnly,
              maxLines: 2,
              style: const TextStyle(fontSize: 12.5),
              decoration: const InputDecoration(
                hintText: 'Add observation note for this step...',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _ratingPill(
    BuildContext context,
    String item,
    _OsceRating rating,
    bool isSelected,
  ) {
    final theme = Theme.of(context);
    final Color activeColor = switch (rating) {
      _OsceRating.poor => AppColors.destructive,
      _OsceRating.satisfactory => Colors.orange.shade700,
      _OsceRating.na => Colors.blueGrey,
      _ => AppColors.primary,
    };

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: _readOnly
          ? null
          : () => setState(() {
                final next = isSelected ? null : rating;
                _ratings[item] = next;
                if (next == _OsceRating.na) {
                  _noteControllers.putIfAbsent(
                      item, () => TextEditingController());
                  _expandedNotes.add(item);
                }
              }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? activeColor : theme.dividerColor,
          ),
        ),
        child: Text(
          rating.label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? Colors.white : theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }

  Widget _readOnlyRow(BuildContext context, String label, String value) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 105,
          child: Text(label, style: TextStyle(fontSize: 12.5, color: muted)),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title) {
    return Text(
      title.toUpperCase(),
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.8,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}
