enum AssetType { image, svg }

AssetType assetTypeFromExt(String extension) {
  final ext = extension.toLowerCase().replaceAll('.', '');
  if (ext == 'svg') return AssetType.svg;
  return AssetType.image;
}

class AssetEntry {
  const AssetEntry({
    required this.id,
    required this.sourcePath,
    required this.assetPath,
    required this.type,
    required this.displayName,
  });

  final String id;
  final String sourcePath;
  final String assetPath;
  final AssetType type;
  final String displayName;

  AssetEntry copyWith({
    String? id,
    String? sourcePath,
    String? assetPath,
    AssetType? type,
    String? displayName,
  }) {
    return AssetEntry(
      id: id ?? this.id,
      sourcePath: sourcePath ?? this.sourcePath,
      assetPath: assetPath ?? this.assetPath,
      type: type ?? this.type,
      displayName: displayName ?? this.displayName,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'sourcePath': sourcePath,
        'assetPath': assetPath,
        'type': type.name,
        'displayName': displayName,
      };

  factory AssetEntry.fromJson(Map<String, dynamic> json) => AssetEntry(
        id: json['id'] as String,
        sourcePath: json['sourcePath'] as String? ?? '',
        assetPath: json['assetPath'] as String,
        type: AssetType.values.firstWhere(
          (e) => e.name == json['type'],
          orElse: () => AssetType.image,
        ),
        displayName: json['displayName'] as String? ?? '',
      );
}

class AssetManifestModel {
  const AssetManifestModel({this.entries = const []});

  final List<AssetEntry> entries;

  AssetEntry? byPath(String path) {
    for (final e in entries) {
      if (e.assetPath == path) return e;
    }
    return null;
  }

  AssetManifestModel copyWith({List<AssetEntry>? entries}) {
    return AssetManifestModel(entries: entries ?? this.entries);
  }

  Map<String, dynamic> toJson() => {
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  factory AssetManifestModel.fromJson(Map<String, dynamic> json) {
    final list = (json['entries'] as List? ?? const [])
        .map((e) => AssetEntry.fromJson(e as Map<String, dynamic>))
        .toList();
    return AssetManifestModel(entries: list);
  }
}
