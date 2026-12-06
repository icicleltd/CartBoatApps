import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/l10n/strings.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';

/// A photo chosen on the device, still in memory.
class PickedPhoto {
  const PickedPhoto({required this.bytes, required this.name});
  final Uint8List bytes;
  final String name;
}

/// Where photos come from. The default opens the gallery / camera; tests provide a fake.
abstract class PhotoSource {
  /// Null when the person cancels. Throws when the camera / gallery cannot be opened.
  Future<PickedPhoto?> pick({required bool camera});
}

class DevicePhotoSource implements PhotoSource {
  final _picker = ImagePicker();

  @override
  Future<PickedPhoto?> pick({required bool camera}) async {
    final file = await _picker.pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 2000,
      maxHeight: 2000,
      imageQuality: 88,
    );
    if (file == null) return null;
    return PickedPhoto(bytes: await file.readAsBytes(), name: file.name);
  }
}

final photoSourceProvider = Provider<PhotoSource>((ref) => DevicePhotoSource());

/// `POST /uploads` (multipart): the server re-encodes the picture and answers with its https URL.
class UploadRepository {
  UploadRepository(this._dio);
  final Dio _dio;

  Future<String> uploadImage(PickedPhoto photo, {String folder = 'products'}) async {
    try {
      final res = await _dio.post(
        '/uploads',
        data: FormData.fromMap({
          'folder': folder,
          'file': MultipartFile.fromBytes(photo.bytes, filename: photo.name.isEmpty ? 'photo.jpg' : photo.name),
        }),
        options: Options(sendTimeout: const Duration(seconds: 60), receiveTimeout: const Duration(seconds: 60)),
      );
      final body = res.data;
      final data = asJson(body is Map ? body['data'] : null);
      final url = usableImageUrl(pick(data, ['secure_url', 'url']));
      if (url == null) throw ApiException(Strings.active.t('m.stock.uploadFailed'));
      return url;
    } catch (e) {
      throw ApiException.from(e);
    }
  }
}

final uploadRepositoryProvider = Provider((ref) => UploadRepository(ref.watch(dioProvider)));
