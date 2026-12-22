import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/services/auth_service.dart';
import '../../../enrollment/domain/repositories/enrollment_repository.dart';
import 'checklist_merger.dart';

class ChecklistRemoteDataSource {
  final AuthService authService;
  final SupabaseClient supabase;
  final EnrollmentRepository enrollmentRepository;

  ChecklistRemoteDataSource(
    this.authService,
    this.supabase,
    this.enrollmentRepository,
  );

  String get _userId => authService.requireUserId();

  Future<List<Map<String, dynamic>>> loadChecklist() async {
    final enrollmentResult = await enrollmentRepository.currentFor(_userId);
    final enrollment = enrollmentResult.fold(
      (failure) => throw failure,
      (enrollment) => enrollment,
    );
    final semesterId = enrollment?.semesterId;
    if (semesterId == null) return [];

    final templates = await supabase
        .from('checklist_templates')
        .select()
        .eq('semester_id', semesterId)
        .order('display_order', ascending: true);
    if (templates.isEmpty) return [];

    final templateIds = templates.map((t) => t['id'] as int).toList();

    // One query for every template the student already has.
    final existing = await supabase
        .from('student_checklists')
        .select()
        .eq('student_id', _userId)
        .inFilter('checklist_item_id', templateIds);

    final existingTemplateIds = existing
        .map((row) => row['checklist_item_id'])
        .toSet();
    final missing = templates
        .where((template) => !existingTemplateIds.contains(template['id']))
        .toList();

    // One batch insert instead of one insert per missing template.
    final List<Map<String, dynamic>> inserted;
    if (missing.isEmpty) {
      inserted = const [];
    } else {
      inserted = await supabase
          .from('student_checklists')
          .upsert(
            [
              for (final template in missing)
                {
                  'student_id': _userId,
                  'checklist_item_id': template['id'],
                  'is_completed': false,
                  'due_date': template['due_date'],
                },
            ],
            onConflict: 'student_id,checklist_item_id',
            ignoreDuplicates: true,
          )
          .select();
    }

    return mergeChecklistRows(
      templates: templates,
      existing: existing,
      inserted: inserted,
    );
  }

  Future<void> toggleItem(int checklistId, bool completed) async {
    final updated = await supabase
        .from('student_checklists')
        .update({
          'is_completed': completed,
          'completed_at': completed
              ? DateTime.now().toUtc().toIso8601String()
              : null,
        })
        .eq('id', checklistId)
        .eq('student_id', _userId)
        .select('id');
    if (updated.isEmpty) {
      throw Exception('Checklist item not found for the signed-in student');
    }
  }
}
