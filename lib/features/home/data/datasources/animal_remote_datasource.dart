import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:animal_record/core/network/api_client.dart';
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/features/home/data/models/animal_data_model.dart';

abstract class AnimalRemoteDataSource {
  Future<AnimalDataModel> createAnimal(Map<String, dynamic> data);
  Future<AnimalDataModel> updateAnimal(String id, Map<String, dynamic> data);
  Future<AnimalDataModel> getAnimalById(String id);
  Future<List<AnimalDataModel>> getAnimalsByOwner(String ownerId);
  Future<List<AnimalDataModel>> getOwnAnimals();
  Future<Map<String, dynamic>> getProfilePictureUploadUrl(
    String animalId,
    String mimeType,
    int fileSize,
  );
  Future<void> confirmProfilePicture(String animalId, String finalUrl);
  Future<void> deleteProfilePicture(String animalId);
  Future<List<AnimalDataModel>> searchAnimals(Map<String, dynamic> queryParams);
}

class AnimalRemoteDataSourceImpl implements AnimalRemoteDataSource {
  final ApiClient apiClient;

  AnimalRemoteDataSourceImpl({required this.apiClient});

  @override
  Future<AnimalDataModel> createAnimal(Map<String, dynamic> data) async {
    final response = await apiClient.post('/animals', data: data);
    return AnimalDataModel.fromJson(response.data);
  }

  @override
  Future<AnimalDataModel> updateAnimal(
    String id,
    Map<String, dynamic> data,
  ) async {
    final response = await apiClient.put('/animals/$id', data: data);
    if (data['isActive'] == false && data.containsKey('deactivationReason')) {
      return getAnimalById(id);
    }

    dynamic responseData = response.data;
    if (responseData is String) {
      try {
        responseData = jsonDecode(responseData);
      } catch (_) {}
    }

    if (responseData is Map<String, dynamic>) {
      return AnimalDataModel.fromJson(responseData);
    }

    // Fallback in case backend returns a simple success string instead of the object
    // We try to construct a partial model using the sent data.
    final patchedData = Map<String, dynamic>.from(data);
    patchedData['id'] = id;
    return AnimalDataModel.fromJson(patchedData);
  }

  @override
  Future<AnimalDataModel> getAnimalById(String id) async {
    final response = await apiClient.get('/animals/$id');

    dynamic responseData = response.data;
    if (responseData is String) {
      try {
        responseData = jsonDecode(responseData);
      } catch (_) {}
    }

    return AnimalDataModel.fromJson(responseData as Map<String, dynamic>);
  }

  @override
  Future<List<AnimalDataModel>> getOwnAnimals() async {
    final response = await apiClient.get<List<dynamic>>('/animals');
    final data = response.data;
    if (data == null) {
      throw const FormatException(
        'No se pudieron verificar los permisos del animal.',
      );
    }
    return data
        .map((json) => AnimalDataModel.fromJson(json as Map<String, dynamic>))
        .toList(growable: false);
  }

  @override
  Future<List<AnimalDataModel>> getAnimalsByOwner(String ownerId) async {
    final response = await apiClient.get('/animals/owner/$ownerId');
    final List<dynamic> list = response.data is List ? response.data : [];
    return list
        .map((json) => AnimalDataModel.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Map<String, dynamic>> getProfilePictureUploadUrl(
    String animalId,
    String mimeType,
    int fileSize,
  ) async {
    final response = await apiClient.get(
      '/animals/$animalId/profile-picture/upload-url',
      queryParameters: {'mimeType': mimeType, 'fileSize': fileSize.toString()},
    );
    return response.data as Map<String, dynamic>;
  }

  @override
  Future<void> confirmProfilePicture(String animalId, String finalUrl) async {
    await apiClient.patch(
      '/animals/$animalId/profile-picture',
      data: {'finalUrl': finalUrl},
    );
  }

  @override
  Future<void> deleteProfilePicture(String animalId) async {
    final path = '/animals/$animalId/profile-picture';
    final response = await apiClient.delete<void>(path);
    if (response.statusCode != 204) {
      throw ApiException(
        statusCode: response.statusCode,
        path: path,
        message: 'No se pudo confirmar que la foto se eliminó.',
      );
    }
  }

  @override
  Future<List<AnimalDataModel>> searchAnimals(
    Map<String, dynamic> queryParams,
  ) async {
    debugPrint('🔍 [SearchAnimals] REQUEST → GET /animals/search');

    final response = await apiClient.get(
      '/animals/search',
      queryParameters: queryParams,
    );

    debugPrint('🔍 [SearchAnimals] RESPONSE Status: ${response.statusCode}');

    dynamic responseData = response.data;
    List<dynamic> list = [];

    if (responseData is List) {
      list = responseData;
      debugPrint('🔍 [SearchAnimals] Parsed as List, count: ${list.length}');
    } else if (responseData is Map<String, dynamic>) {
      if (responseData.containsKey('data') && responseData['data'] is List) {
        list = responseData['data'];
        debugPrint(
          '🔍 [SearchAnimals] Parsed from "data" key, count: ${list.length}',
        );
      } else if (responseData.containsKey('items') &&
          responseData['items'] is List) {
        list = responseData['items'];
        debugPrint(
          '🔍 [SearchAnimals] Parsed from "items" key, count: ${list.length}',
        );
      } else if (responseData.containsKey('animals') &&
          responseData['animals'] is List) {
        list = responseData['animals'];
        debugPrint(
          '🔍 [SearchAnimals] Parsed from "animals" key, count: ${list.length}',
        );
      } else {
        debugPrint(
          '🔍 [SearchAnimals] ⚠️ Response is Map but no recognized list key found.',
        );
      }
    } else {
      debugPrint(
        '🔍 [SearchAnimals] ⚠️ Unexpected response type: ${responseData.runtimeType}',
      );
    }

    return list
        .map((json) => AnimalDataModel.fromJson(json as Map<String, dynamic>))
        .toList();
  }
}
