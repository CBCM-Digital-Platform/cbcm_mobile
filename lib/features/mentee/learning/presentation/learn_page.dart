import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_drawer.dart';
import '../../../../core/widgets/main_app_bar.dart';
import '../../../../routing/app_routes.dart';
import '../../../progress/presentation/my_progress_section.dart';
import '../../../resources/data/resources_providers.dart';
import '../../../resources/domain/resource_models.dart';
import '../data/module_completion_repository.dart';

class LearnPage extends ConsumerWidget {
  const LearnPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      drawer: const AppDrawer(),
      appBar: const MainAppBar(
        title: 'Learning',
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(myAssignedModulesProgressProvider);
            ref.invalidate(myResourcesProvider);
          },
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const _SectionTitle('My Learning Modules'),
              const _MyLearningModulesSection(),
              const SizedBox(height: 24),
              const _SectionTitle('My Competencies'),
            const MyProgressSection(),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () => context.push(AppRoutes.menteeAssessments),
              child: AppCard(
                child: Row(
                  children: [
                    Icon(Icons.assignment_turned_in_outlined, color: AppColors.primary),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Formal competency assessments & sign-offs',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () => context.push(AppRoutes.menteeCertificates),
              child: AppCard(
                child: Row(
                  children: [
                    const Icon(Icons.workspace_premium_outlined, color: Color(0xFFB8860B)),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Clinical certificates & credentials',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            const _SectionTitle('Clinical Logbook'),
            GestureDetector(
              onTap: () => context.push(AppRoutes.menteeLogbook),
              child: AppCard(
                child: Row(
                  children: [
                    Icon(Icons.menu_book_outlined, color: AppColors.primary),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Record procedures and patient encounters for mentor sign-off',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            const _SectionTitle('Resources'),
            GestureDetector(
              onTap: () => context.push(AppRoutes.menteeResources),
              child: AppCard(
                child: Row(
                  children: [
                    Icon(Icons.folder_open_outlined, color: AppColors.primary),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Resource library: handbooks, videos and audio, available offline',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: Theme.of(context)
            .textTheme
            .titleMedium
            ?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }
}

class _MyLearningModulesSection extends ConsumerStatefulWidget {
  const _MyLearningModulesSection();

  @override
  ConsumerState<_MyLearningModulesSection> createState() =>
      _MyLearningModulesSectionState();
}

class _MyLearningModulesSectionState
    extends ConsumerState<_MyLearningModulesSection> {
  final Set<int> _confirmingModuleIds = {};

  Future<void> _confirmCompletion(int moduleId) async {
    setState(() => _confirmingModuleIds.add(moduleId));
    try {
      await ref
          .read(moduleCompletionRepositoryProvider)
          .confirmModuleCompletion(moduleId);
      ref.invalidate(myAssignedModulesProgressProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Module marked as completed.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not confirm module completion: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _confirmingModuleIds.remove(moduleId));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final modulesAsync = ref.watch(myAssignedModulesProgressProvider);
    final myResourcesAsync = ref.watch(myResourcesProvider);
    final resources = myResourcesAsync.value ?? const <ResourceAssignmentRecord>[];
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final totalByModule = <int, int>{};
    final completedByModule = <int, int>{};
    for (final rec in resources) {
      final modId = rec.resource?.moduleId;
      if (modId == null) continue;
      totalByModule[modId] = (totalByModule[modId] ?? 0) + 1;
      if (rec.isCompleted) {
        completedByModule[modId] = (completedByModule[modId] ?? 0) + 1;
      }
    }

    return modulesAsync.when(
      loading: () => const AppCard(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (e, _) => AppCard(
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: Color(0xFFDC2626)),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('Could not load your learning modules.'),
            ),
            TextButton(
              onPressed: () =>
                  ref.invalidate(myAssignedModulesProgressProvider),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
      data: (modules) {
        if (modules.isEmpty) {
          return AppCard(
            child: Row(
              children: [
                Icon(
                  Icons.menu_book_outlined,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.textSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'No learning modules assigned yet.',
                    style: TextStyle(
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return Column(
          children: [
            for (final m in modules) ...[
              Builder(builder: (context) {
                final totalRes = totalByModule[m.moduleId] ?? 0;
                final completedRes = completedByModule[m.moduleId] ?? 0;
                final resPct =
                    totalRes > 0 ? (completedRes / totalRes) * 100.0 : 0.0;
                final displayPct = m.isCompleted
                    ? 100.0
                    : (m.completionPercentage > resPct
                        ? m.completionPercentage
                        : resPct);
                final statusLabel = m.isCompleted
                    ? 'Completed'
                    : (displayPct > 0 || m.status == 'in_progress'
                        ? 'In Progress'
                        : 'Not Started');
                final statusColor = m.isCompleted
                    ? const Color(0xFF16A34A)
                    : (displayPct > 0 || m.status == 'in_progress'
                        ? AppColors.warning
                        : AppColors.primary);
                final canConfirm =
                    !m.isCompleted && totalRes > 0 && completedRes == totalRes;
                final isBusy = _confirmingModuleIds.contains(m.moduleId);

                return GestureDetector(
                  onTap: () => context.push(AppRoutes.menteeResources),
                  child: AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              m.isCompleted
                                  ? Icons.check_circle
                                  : Icons.menu_book_outlined,
                              color: m.isCompleted
                                  ? const Color(0xFF16A34A)
                                  : AppColors.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                m.moduleTitle ?? 'Module ${m.moduleId}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                statusLabel,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: statusColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (totalRes > 0) ...[
                          const SizedBox(height: 6),
                          Text(
                            '$completedRes of $totalRes assigned resources completed',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: (displayPct / 100).clamp(0.0, 1.0),
                                  minHeight: 6,
                                  backgroundColor: isDark
                                      ? AppColors.darkBorder
                                      : AppColors.border.withValues(alpha: 0.6),
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    m.isCompleted
                                        ? const Color(0xFF16A34A)
                                        : AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '${displayPct.round()}%',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? AppColors.darkTextSecondary
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        if (canConfirm) ...[
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.icon(
                              onPressed: isBusy
                                  ? null
                                  : () => _confirmCompletion(m.moduleId),
                              icon: isBusy
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.check_circle_outline,
                                      size: 16),
                              label: Text(
                                isBusy ? 'Confirming...' : 'Confirm Completion',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }
}
