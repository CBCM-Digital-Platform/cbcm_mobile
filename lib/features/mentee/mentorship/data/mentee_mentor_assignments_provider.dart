import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../messaging/data/messaging_providers.dart';
import '../../../messaging/data/temporary_contacts.dart';
import '../../../messaging/domain/message_models.dart';
import '../../../progress/data/progress_repository.dart';

int? _asInt(Object? v) => v == null ? null : int.tryParse('$v');
DateTime? _asDate(Object? v) =>
    v == null ? null : DateTime.tryParse(v.toString());

class MenteeMentorAssignment {
  const MenteeMentorAssignment({
    required this.mentorId,
    required this.mentorName,
    this.mentorEmail,
    this.mentorPhone,
    this.status = 'active',
    this.cycleId,
    this.cycleName,
    this.cycleStartDate,
    this.cycleEndDate,
    this.thematicAreaId,
    this.thematicAreaName,
    this.facilityName,
    this.messageUser,
  });

  final int mentorId;
  final String mentorName;
  final String? mentorEmail;
  final String? mentorPhone;
  final String status;
  final int? cycleId;
  final String? cycleName;
  final DateTime? cycleStartDate;
  final DateTime? cycleEndDate;
  final int? thematicAreaId;
  final String? thematicAreaName;
  final String? facilityName;
  final MessageUser? messageUser;
}

/// Fetches all mentor assignments for the signed-in mentee from
/// GET /assignments/mentees/{menteeId}/assignments, enriching cycle and
/// thematic area names from the backend when not nested.
final menteeMentorAssignmentsProvider =
    FutureProvider<List<MenteeMentorAssignment>>((ref) async {
  final menteeId = await ref.watch(currentUserIdProvider.future);
  if (menteeId == null || menteeId <= 0) return const [];

  final dio = ref.watch(dioProvider);
  final contacts = ref.watch(mentorContactsProvider);
  final contactById = <int, MessageUser>{
    for (final c in contacts) c.id: c,
  };

  final res = await dio.get('/assignments/mentees/$menteeId/assignments');
  final raw = res.data;
  final list = raw is Map && raw['data'] is List
      ? raw['data'] as List
      : (raw is List ? raw : const <dynamic>[]);

  final items = <MenteeMentorAssignment>[];
  final missingAreaIds = <int>{};
  final missingCycleIds = <int>{};

  for (final entry in list) {
    if (entry is! Map) continue;
    final a = Map<String, dynamic>.from(entry);
    final status = (a['status'] ?? 'active').toString();
    final lower = status.toLowerCase();
    if (lower == 'revoked' || lower == 'cancelled' || lower == 'inactive') {
      continue;
    }

    final mentorMap = a['mentor'] is Map ? a['mentor'] as Map : null;
    final mentorId = _asInt(
      mentorMap?['id'] ?? a['mentorId'] ?? a['mentor_id'],
    );
    if (mentorId == null || mentorId <= 0) continue;

    final contact = contactById[mentorId];
    final mentorName = (mentorMap?['fullName'] ??
            mentorMap?['full_name'] ??
            mentorMap?['name'] ??
            a['mentorName'] ??
            a['mentor_name'] ??
            contact?.fullName ??
            'Mentor #$mentorId')
        .toString()
        .trim();
    final mentorEmail =
        (mentorMap?['email'] ?? a['mentorEmail'])?.toString().trim();
    final mentorPhone =
        (mentorMap?['phone'] ?? a['mentorPhone'])?.toString().trim();

    final cyc = a['cycle'] is Map
        ? a['cycle'] as Map
        : (a['mentorship_cycle'] is Map ? a['mentorship_cycle'] as Map : null);
    final cycleId = _asInt(cyc?['id'] ?? a['cycleId'] ?? a['cycle_id']);
    final cycleName = (cyc?['name'] ??
            cyc?['title'] ??
            a['cycleName'] ??
            a['cycle_name'])
        ?.toString()
        .trim();
    final cycleStart = _asDate(
        cyc?['startDate'] ?? cyc?['start_date'] ?? a['start_date']);
    final cycleEnd =
        _asDate(cyc?['endDate'] ?? cyc?['end_date'] ?? a['end_date']);

    final ta = a['thematicArea'] is Map
        ? a['thematicArea'] as Map
        : (a['thematic_area'] is Map
            ? a['thematic_area'] as Map
            : (cyc?['thematicArea'] is Map
                ? cyc!['thematicArea'] as Map
                : (cyc?['thematic_area'] is Map
                    ? cyc!['thematic_area'] as Map
                    : null)));
    final taId = _asInt(ta?['id'] ??
        a['thematicAreaId'] ??
        a['thematic_area_id'] ??
        cyc?['thematicAreaId'] ??
        cyc?['thematic_area_id']);
    final taName = (ta?['name'] ??
            ta?['title'] ??
            a['thematicAreaName'] ??
            a['thematic_area_name'] ??
            cyc?['thematicAreaName'] ??
            cyc?['thematic_area_name'])
        ?.toString()
        .trim();

    final fac = a['facility'] is Map ? a['facility'] as Map : null;
    final facName =
        (fac?['name'] ?? a['facilityName'] ?? a['facility_name'])
            ?.toString()
            .trim();

    if (taId != null && (taName == null || taName.isEmpty)) {
      missingAreaIds.add(taId);
    }
    if (cycleId != null &&
        (cycleName == null ||
            cycleName.isEmpty ||
            cycleStart == null ||
            cycleEnd == null ||
            taName == null ||
            taName.isEmpty)) {
      missingCycleIds.add(cycleId);
    }

    items.add(
      MenteeMentorAssignment(
        mentorId: mentorId,
        mentorName: mentorName,
        mentorEmail: mentorEmail,
        mentorPhone: mentorPhone,
        status: status,
        cycleId: cycleId,
        cycleName: cycleName,
        cycleStartDate: cycleStart,
        cycleEndDate: cycleEnd,
        thematicAreaId: taId,
        thematicAreaName: taName,
        facilityName: facName,
        messageUser: contact ??
            MessageUser(
              id: mentorId,
              fullName: mentorName,
              role: 'mentor',
              email: mentorEmail ?? '',
            ),
      ),
    );
  }

  final areaById = <int, String>{};
  if (missingAreaIds.isNotEmpty || missingCycleIds.isNotEmpty) {
    try {
      final cached = await ref.watch(thematicAreaNamesProvider.future);
      areaById.addAll(cached);
    } catch (_) {}
  }

  final cycleById = <int, Map<String, dynamic>>{};
  final cycleAreaNamesById = <int, String>{};
  final cycleFirstAreaId = <int, int>{};
  if (missingCycleIds.isNotEmpty) {
    await Future.wait([
      for (final cid in missingCycleIds) ...[
        dio.get(ApiEndpoints.cycleDetails(cid)).then((cRes) {
          final cRaw = cRes.data;
          final cData = cRaw is Map && cRaw['data'] is Map
              ? Map<String, dynamic>.from(cRaw['data'] as Map)
              : (cRaw is Map ? Map<String, dynamic>.from(cRaw) : null);
          if (cData != null) cycleById[cid] = cData;
        }).catchError((_) {}),
        dio.get(ApiEndpoints.cycleThematicAreas(cid)).then((tRes) {
          final tRaw = tRes.data;
          dynamic payload = tRaw is Map && tRaw.containsKey('data')
              ? tRaw['data']
              : tRaw;
          if (payload is Map) {
            payload = payload['items'] ??
                payload['thematicAreas'] ??
                payload['thematic_areas'] ??
                payload['data'];
          }
          if (payload is List) {
            final names = <String>[];
            for (final item in payload) {
              if (item is! Map) continue;
              final id = _asInt(item['id'] ?? item['thematicAreaId'] ?? item['thematic_area_id']);
              if (id != null && !cycleFirstAreaId.containsKey(cid)) {
                cycleFirstAreaId[cid] = id;
              }
              final n = (item['name'] ?? item['title'] ?? item['code'])
                  ?.toString()
                  .trim();
              if (n != null && n.isNotEmpty && !names.contains(n)) {
                names.add(n);
              }
            }
            if (names.isNotEmpty) {
              cycleAreaNamesById[cid] = names.join(', ');
            }
          }
        }).catchError((_) {}),
      ],
    ]);
  }

  if (areaById.isEmpty && cycleById.isEmpty && cycleAreaNamesById.isEmpty) {
    // Also include any mentor from contacts not already in assignments.
    final seenIds = {for (final i in items) i.mentorId};
    for (final c in contacts) {
      if (!seenIds.contains(c.id)) {
        items.add(
          MenteeMentorAssignment(
            mentorId: c.id,
            mentorName: c.fullName,
            mentorEmail: c.email,
            messageUser: c,
          ),
        );
      }
    }
    return items;
  }

  final enriched = <MenteeMentorAssignment>[
    for (final m in items)
      () {
        final cData = m.cycleId != null ? cycleById[m.cycleId!] : null;
        final cTa = cData?['thematicArea'] is Map
            ? cData!['thematicArea'] as Map
            : (cData?['thematic_area'] is Map
                ? cData!['thematic_area'] as Map
                : null);
        final resolvedTaId = m.thematicAreaId ??
            _asInt(cTa?['id'] ??
                cData?['thematicAreaId'] ??
                cData?['thematic_area_id']) ??
            (m.cycleId != null ? cycleFirstAreaId[m.cycleId!] : null);
        final cTaList = cData?['thematicAreas'] is List
            ? cData!['thematicAreas'] as List
            : (cData?['thematic_areas'] is List
                ? cData!['thematic_areas'] as List
                : null);
        final cTaListNames = cTaList == null
            ? null
            : [
                for (final item in cTaList)
                  if (item is Map)
                    (item['name'] ?? item['title'] ?? item['code'])
                        ?.toString()
                        .trim(),
              ].whereType<String>().where((s) => s.isNotEmpty).join(', ');
        final resolvedTaName = (m.thematicAreaName?.isNotEmpty == true)
            ? m.thematicAreaName
            : ((cTa?['name'] ??
                        cTa?['title'] ??
                        cData?['thematicAreaName'] ??
                        cData?['thematic_area_name'])
                    ?.toString()
                    .trim() ??
                (cTaListNames != null && cTaListNames.isNotEmpty
                    ? cTaListNames
                    : null) ??
                (m.cycleId != null ? cycleAreaNamesById[m.cycleId!] : null) ??
                (resolvedTaId != null ? areaById[resolvedTaId] : null));
        return MenteeMentorAssignment(
          mentorId: m.mentorId,
          mentorName: m.mentorName,
          mentorEmail: m.mentorEmail,
          mentorPhone: m.mentorPhone,
          status: m.status,
          cycleId: m.cycleId,
          cycleName: (m.cycleName?.isNotEmpty == true)
              ? m.cycleName
              : (cData?['name'] ?? cData?['title'])?.toString().trim(),
          cycleStartDate: m.cycleStartDate ??
              _asDate(cData?['startDate'] ?? cData?['start_date']),
          cycleEndDate: m.cycleEndDate ??
              _asDate(cData?['endDate'] ?? cData?['end_date']),
          thematicAreaId: resolvedTaId,
          thematicAreaName: resolvedTaName,
          facilityName: m.facilityName,
          messageUser: m.messageUser,
        );
      }(),
  ];

  final seenIds = {for (final i in enriched) i.mentorId};
  for (final c in contacts) {
    if (!seenIds.contains(c.id)) {
      enriched.add(
        MenteeMentorAssignment(
          mentorId: c.id,
          mentorName: c.fullName,
          mentorEmail: c.email,
          messageUser: c,
        ),
      );
    }
  }
  return enriched;
});
