import 'package:flutter/material.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/widgets/app_drawer.dart';
import '../../../../core/widgets/main_app_bar.dart';
import '../../../certificates/presentation/certificates_page.dart';
import '../../../logbook/presentation/mentee_logbook_page.dart';
import '../../../progress/presentation/competencies_page.dart';
import '../../resources/presentation/resources_page.dart';

class LearnPage extends StatelessWidget {
  const LearnPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = theme.colorScheme.onSurfaceVariant;

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        drawer: const AppDrawer(),
        appBar: const MainAppBar(title: 'Learning'),
        body: SafeArea(
          child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: theme.cardColor,
                  border: Border(
                    bottom: BorderSide(
                      color: isDark
                          ? AppColors.darkBorder
                          : const Color(0xFFE5E7EB),
                    ),
                  ),
                ),
                child: TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  indicatorColor: AppColors.primary,
                  indicatorWeight: 3,
                  labelColor: AppColors.primary,
                  unselectedLabelColor: muted,
                  labelStyle: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                  tabs: const [
                    Tab(
                      icon: Icon(Icons.school_outlined, size: 19),
                      text: 'Courses & Resources',
                    ),
                    Tab(
                      icon: Icon(Icons.menu_book_outlined, size: 19),
                      text: 'Clinical Logbook',
                    ),
                    Tab(
                      icon: Icon(Icons.insights_outlined, size: 19),
                      text: 'Competency Progress',
                    ),
                    Tab(
                      icon: Icon(Icons.workspace_premium_outlined, size: 19),
                      text: 'Certificates',
                    ),
                  ],
                ),
              ),
              const Expanded(
                child: TabBarView(
                  children: [
                    ResourcesPage(embedded: true),
                    MenteeLogbookPage(embedded: true),
                    CompetenciesPage(embedded: true),
                    CertificatesPage(embedded: true),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
