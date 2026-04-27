import 'asset_model.dart';
import 'layer_model.dart';
import 'trigger_model.dart';

class SceneModel {
  const SceneModel({
    this.name = 'Untitled Scene',
    this.widgetClassName = 'GeneratedSceneWidget',
    this.canvasX = 0,
    this.canvasY = 0,
    this.canvasWidth = 800,
    this.canvasHeight = 600,
    this.backgroundColor = 0xFFF5F5F5,
    this.durationSeconds = 5,
    this.fps = 30,
    this.layers = const [],
    this.triggers = const [],
    this.assets = const AssetManifestModel(),
  });

  final String name;

  /// Name of the generated Dart widget class.
  final String widgetClassName;

  /// Workspace-only artboard origin used by the editor canvas interaction
  /// engine. Runtime rendering/export still treats the scene canvas as local
  /// 0,0 so generated widgets keep their fixed design size.
  final double canvasX;
  final double canvasY;
  final double canvasWidth;
  final double canvasHeight;
  final int backgroundColor;
  final double durationSeconds;
  final int fps;

  final List<LayerModel> layers;
  final List<TriggerModel> triggers;
  final AssetManifestModel assets;

  int get totalFrames => (durationSeconds * fps).round().clamp(1, 1 << 30);

  SceneModel copyWith({
    String? name,
    String? widgetClassName,
    double? canvasX,
    double? canvasY,
    double? canvasWidth,
    double? canvasHeight,
    int? backgroundColor,
    double? durationSeconds,
    int? fps,
    List<LayerModel>? layers,
    List<TriggerModel>? triggers,
    AssetManifestModel? assets,
  }) {
    return SceneModel(
      name: name ?? this.name,
      widgetClassName: widgetClassName ?? this.widgetClassName,
      canvasX: canvasX ?? this.canvasX,
      canvasY: canvasY ?? this.canvasY,
      canvasWidth: canvasWidth ?? this.canvasWidth,
      canvasHeight: canvasHeight ?? this.canvasHeight,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      fps: fps ?? this.fps,
      layers: layers ?? this.layers,
      triggers: triggers ?? this.triggers,
      assets: assets ?? this.assets,
    );
  }

  LayerModel? layerById(String id) {
    for (final l in layers) {
      if (l.id == id) return l;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'widgetClassName': widgetClassName,
    'canvasX': canvasX,
    'canvasY': canvasY,
    'canvasWidth': canvasWidth,
    'canvasHeight': canvasHeight,
    'backgroundColor': backgroundColor,
    'durationSeconds': durationSeconds,
    'fps': fps,
    'assets': assets.toJson(),
    'layers': layers.map((l) => l.toJson()).toList(),
    'triggers': triggers.map((t) => t.toJson()).toList(),
  };

  factory SceneModel.fromJson(Map<String, dynamic> json) => SceneModel(
    name: json['name'] as String? ?? 'Untitled Scene',
    widgetClassName:
        json['widgetClassName'] as String? ?? 'GeneratedSceneWidget',
    canvasX: (json['canvasX'] as num?)?.toDouble() ?? 0,
    canvasY: (json['canvasY'] as num?)?.toDouble() ?? 0,
    canvasWidth: (json['canvasWidth'] as num?)?.toDouble() ?? 800,
    canvasHeight: (json['canvasHeight'] as num?)?.toDouble() ?? 600,
    backgroundColor: (json['backgroundColor'] as num?)?.toInt() ?? 0xFFF5F5F5,
    durationSeconds: (json['durationSeconds'] as num?)?.toDouble() ?? 5,
    fps: (json['fps'] as num?)?.toInt() ?? 30,
    assets: json['assets'] == null
        ? const AssetManifestModel()
        : AssetManifestModel.fromJson(json['assets'] as Map<String, dynamic>),
    layers: ((json['layers'] as List?) ?? const [])
        .map((l) => LayerModel.fromJson(l as Map<String, dynamic>))
        .toList(),
    triggers: ((json['triggers'] as List?) ?? const [])
        .map((t) => TriggerModel.fromJson(t as Map<String, dynamic>))
        .toList(),
  );
}
