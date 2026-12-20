import 'package:dio/dio.dart';

import '../../core/app_exception.dart';
import '../models/contact_model.dart';

class UsersRemoteDataSource {
  final Dio dio;
  UsersRemoteDataSource({Dio? dio})
    : dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: 'https://dummyjson.com',
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 10),
              sendTimeout: const Duration(seconds: 10),
            ),
          );

  Future<List<ContactModel>> fetchUsers({
    required int limit,
    required int skip,
  }) async {
    return _safeCall(() async {
      final response = await dio.get(
        '/users',
        queryParameters: {'limit': limit, 'skip': skip},
      );
      final users = (response.data['users'] as List).cast<Map>();
      return users
          .map((json) => ContactModel.fromJson(Map<String, dynamic>.from(json)))
          .toList();
    });
  }

  Future<List<ContactModel>> searchUsers(String query) async {
    return _safeCall(() async {
      final response = await dio.get(
        '/users/search',
        queryParameters: {'q': query},
      );
      final users = (response.data['users'] as List).cast<Map>();
      return users
          .map((json) => ContactModel.fromJson(Map<String, dynamic>.from(json)))
          .toList();
    });
  }

  Future<ContactModel?> getUser(String id) async {
    return _safeCall(() async {
      final response = await dio.get('/users/$id');
      return ContactModel.fromJson(Map<String, dynamic>.from(response.data));
    });
  }

  Future<ContactModel> createUser(Map<String, dynamic> payload) async {
    return _safeCall(() async {
      final response = await dio.post('/users/add', data: payload);
      return ContactModel.fromJson(Map<String, dynamic>.from(response.data));
    });
  }

  Future<ContactModel> updateUser(
    String id,
    Map<String, dynamic> payload,
  ) async {
    return _safeCall(() async {
      final response = await dio.put('/users/$id', data: payload);
      return ContactModel.fromJson(Map<String, dynamic>.from(response.data));
    });
  }

  Future<void> deleteUser(String id) async {
    await _safeCall(() async {
      await dio.delete('/users/$id');
    });
  }

  Future<T> _safeCall<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (error) {
      throw AppException(
        error.type == DioExceptionType.connectionError ||
                error.type == DioExceptionType.connectionTimeout
            ? 'No network connection'
            : 'Request failed',
        statusCode: error.response?.statusCode,
      );
    } catch (_) {
      throw const AppException('Unexpected network error');
    }
  }
}
