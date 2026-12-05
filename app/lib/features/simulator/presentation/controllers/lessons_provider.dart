import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:scamshield/core/di/injection.dart';
import 'package:scamshield/features/simulator/domain/entities/lesson.dart';
import 'package:scamshield/features/simulator/domain/usecases/get_lessons.dart';

part 'lessons_provider.g.dart';

/// How many lessons one Simulator round shows (there are 30 in total).
const lessonsPerRound = 10;

/// One round: 10 lessons picked at random, so each visit feels new.
/// "Try again" on the error view (or a new visit) picks a fresh 10.
@riverpod
Future<List<Lesson>> lessons(Ref ref) async {
  final all = await getIt<GetLessons>()();
  return (List.of(all)..shuffle()).take(lessonsPerRound).toList();
}