import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_drawer.dart';
import '../../../../core/widgets/main_app_bar.dart';
import '../../../../routing/app_routes.dart';
import '../../../progress/presentation/my_progress_section.dart';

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
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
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
