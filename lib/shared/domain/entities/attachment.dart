import 'package:equatable/equatable.dart';

/// File attachment entity
class Attachment extends Equatable {
  const Attachment({
    required this.filename,
    required this.fullpath,
    required this.md5,
    required this.size,
  });

  final String filename;
  final String fullpath;
  final String md5;
  final int size; // in bytes

  @override
  List<Object?> get props => [filename, fullpath, md5, size];
}
