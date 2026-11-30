import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:scamshield/core/network/api_endpoints.dart';
import 'package:scamshield/core/network/failure.dart';
import 'package:scamshield/features/simulator/data/datasources/bundled_lessons.dart';

@lazySingleton
class LessonRemoteDataSource {
  LessonRemoteDataSource(this._dio);

  final Dio _dio;

  /// Lessons from the backend (GET /lessons). If the backend can't be reached
  /// (laptop off, no internet), the copy bundled in the app is used instead,
  /// so the Simulator never shows an error to a user or a judge.
  Future<Object?> getLessons() async {
    try {
      return await guardRequest(() async => (await _dio.get<Object?>(ApiEndpoints.lessons)).data);
    } on Object {
      return loadBundledLessons();
    }
  }
}
