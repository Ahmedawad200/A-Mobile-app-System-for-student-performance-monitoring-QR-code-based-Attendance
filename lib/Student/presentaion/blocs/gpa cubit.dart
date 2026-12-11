import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../helpers/LocalDatabase GPA calculator.dart';
import '../../../helpers/gradeToPoints.dart';
import '../../data/models/Course.dart';
import '../../data/models/Semester.dart';
import 'gpa state.dart';


class GpaCubit extends Cubit<GpaState> {
  GpaCubit() : super(GpaInitial());

  Future<void> loadAll({bool silent = false}) async {
    if (!silent) emit(GpaLoading());
    try {
      await _loadAndEmit();
    } catch (e) {
      try {
        // Self-heal path for SQLCipher migration/key mismatch on legacy GPA DB.
        await LocalDb.resetDatabase();
        await _loadAndEmit();
      } catch (_) {
        emit(GpaError(e.toString()));
      }
    }
  }

  /// Reloads data and emits [GpaLoaded] without showing loading state.
  /// Use after delete/add/update so the UI updates in place instead of full refresh.
  Future<void> _loadAndEmit() async {
    final semesters = await LocalDb.loadAllSemestersWithCourses();
    for (final s in semesters) {
      s.totalCredits = s.courses.fold<int>(0, (a, b) => a + b.credits);
      s.gpa = calculateSemesterGpa(s.courses);
    }
    final cumulative = calculateCumulativeGpa(semesters);
    emit(GpaLoaded(semesters: semesters, cumulativeGpa: cumulative));
  }

  Future<void> addSemester(String title, {int rank = 0}) async {
    final sem = Semester(title: title, rank: rank);
    final id = await LocalDb.insertSemester(sem);
    sem.id = id;
    await _loadAndEmit();
  }

  Future<void> deleteSemester(int id) async {
    await LocalDb.deleteSemester(id);
    await _loadAndEmit();
  }

  Future<void> addCourse(int semesterId, String name, int credits, String grade) async {
    final c = Course(semesterId: semesterId, name: name, credits: credits, grade: grade);
    final id = await LocalDb.insertCourse(c);
    c.id = id;
    await _recalculateSemester(semesterId);
    await _loadAndEmit();
  }

  Future<void> updateCourse(Course course) async {
    await LocalDb.updateCourse(course);
    await _recalculateSemester(course.semesterId);
    await _loadAndEmit();
  }

  Future<void> deleteCourse(int courseId, int semesterId) async {
    await LocalDb.deleteCourse(courseId);
    await _recalculateSemester(semesterId);
    await _loadAndEmit();
  }

  Future<void> _recalculateSemester(int semesterId) async {
    final existingSem = await LocalDb.getSemesterById(semesterId);
    if (existingSem == null) return;

    final courses = existingSem.courses;
    final gpa = calculateSemesterGpa(courses);
    final totalCredits = courses.fold<int>(0, (a, b) => a + b.credits);

    final updatedSem = Semester(
      id: semesterId,
      title: existingSem.title,
      rank: existingSem.rank,
      gpa: gpa,
      totalCredits: totalCredits,
      courses: courses,
    );

    await LocalDb.updateSemester(updatedSem);
  }
}