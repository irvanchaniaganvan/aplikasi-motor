import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

enum CloudAttachmentType { vehiclePhoto, serviceReceipt }

class CloudAttachment {
  const CloudAttachment({
    required this.vehicleId,
    required this.type,
    required this.key,
    required this.objectPath,
    required this.contentType,
  });

  final String vehicleId;
  final CloudAttachmentType type;
  final String key;
  final String objectPath;
  final String contentType;

  factory CloudAttachment.fromJson(Map<String, dynamic> json) {
    final vehicleId = json['local_id'];
    final rawType = json['attachment_type'];
    final key = json['attachment_key'];
    final path = json['object_path'];
    final contentType = json['content_type'];
    final type = CloudAttachmentType.values.where((value) {
      return value.name == _typeNameFromDatabase(rawType);
    }).firstOrNull;
    if (vehicleId is! String ||
        vehicleId.isEmpty ||
        key is! String ||
        key.isEmpty ||
        path is! String ||
        contentType is! String ||
        type == null) {
      throw const FormatException('Metadata lampiran cloud tidak valid.');
    }
    return CloudAttachment(
      vehicleId: vehicleId,
      type: type,
      key: key,
      objectPath: path,
      contentType: contentType,
    );
  }
}

String? _typeNameFromDatabase(Object? value) => switch (value) {
  'vehicle_photo' => 'vehiclePhoto',
  'service_receipt' => 'serviceReceipt',
  _ => null,
};

/// Private Supabase Storage operations. Consent must be collected by the UI
/// before calling [uploadFile]; this service never uploads on its own.
class CloudAttachmentService {
  CloudAttachmentService(this._client);

  static const bucket = 'rawatin-private';
  static const maxBytes = 10 * 1024 * 1024;
  static const _contentTypes = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
  };

  final SupabaseClient _client;

  Future<CloudAttachment> uploadFile({
    required File file,
    required String vehicleId,
    required CloudAttachmentType type,
    required String key,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('Masuk sebelum mengunggah lampiran.');
    _validateSegment(vehicleId, 'ID kendaraan');
    _validateSegment(key, 'ID lampiran');
    final extension = file.path.split('.').last.toLowerCase();
    final contentType = _contentTypes[extension];
    if (contentType == null) {
      throw const FormatException('Format file harus JPG, PNG, atau WebP.');
    }
    final size = await file.length();
    if (size == 0 || size > maxBytes) {
      throw const FormatException('Ukuran file harus lebih kecil dari 10 MB.');
    }

    final path = '$userId/$vehicleId/${type.name}/$key.$extension';
    await _client.storage
        .from(bucket)
        .upload(
          path,
          file,
          fileOptions: FileOptions(contentType: contentType, upsert: false),
        );
    try {
      await _client.from('vehicle_attachments').insert({
        'user_id': userId,
        'local_id': vehicleId,
        'attachment_type': _databaseType(type),
        'attachment_key': key,
        'object_path': path,
        'content_type': contentType,
      });
    } catch (_) {
      // Avoid leaving an unindexed object behind. The local source is untouched.
      try {
        await _client.storage.from(bucket).remove([path]);
      } catch (_) {
        // The original metadata error remains the useful failure to report.
      }
      rethrow;
    }
    return CloudAttachment(
      vehicleId: vehicleId,
      type: type,
      key: key,
      objectPath: path,
      contentType: contentType,
    );
  }

  Future<List<CloudAttachment>> listForVehicle(String vehicleId) async {
    _validateSegment(vehicleId, 'ID kendaraan');
    final rows = await _client
        .from('vehicle_attachments')
        .select(
          'local_id, attachment_type, attachment_key, object_path, content_type',
        )
        .eq('local_id', vehicleId)
        .order('created_at');
    return rows
        .map((row) => CloudAttachment.fromJson(row))
        .toList(growable: false);
  }

  Future<List<int>> download(CloudAttachment attachment) async {
    _validateSegment(attachment.vehicleId, 'ID kendaraan');
    final userId = _client.auth.currentUser?.id;
    if (userId == null || !attachment.objectPath.startsWith('$userId/')) {
      throw StateError('Lampiran bukan milik akun yang sedang masuk.');
    }
    return _client.storage.from(bucket).download(attachment.objectPath);
  }

  Future<String> downloadToFile({
    required CloudAttachment attachment,
    required String destinationPath,
  }) async {
    final file = File(destinationPath);
    if (await file.exists()) return destinationPath;
    final bytes = await download(attachment);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(Uint8List.fromList(bytes), flush: true);
    return destinationPath;
  }

  Future<void> delete(CloudAttachment attachment) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || !attachment.objectPath.startsWith('$userId/')) {
      throw StateError('Lampiran bukan milik akun yang sedang masuk.');
    }
    await _client.storage.from(bucket).remove([attachment.objectPath]);
    await _client
        .from('vehicle_attachments')
        .delete()
        .eq('object_path', attachment.objectPath);
  }
}

String _databaseType(CloudAttachmentType type) => switch (type) {
  CloudAttachmentType.vehiclePhoto => 'vehicle_photo',
  CloudAttachmentType.serviceReceipt => 'service_receipt',
};

void _validateSegment(String value, String label) {
  if (value.isEmpty || !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(value)) {
    throw FormatException('$label tidak valid.');
  }
}

String newCloudAttachmentKey() =>
    '${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32).toRadixString(16)}';
