import 'asset_model.dart';
import 'layer_model.dart';
import 'trigger_model.dart';

class SceneModel {
  const SceneModel({
    this.name = 'Untitled Scene',
    this.widgetClassName = 'GeneratedSceneWidget',
    this.canvasWidth = 800,
    this.canvasHeight = 600,
    this.backgroundColor = 0xFFF5F5F5,
    this.layers = const [],
    this.triggers = const [],
    this.assets = const AssetManifestModel(),
  });

  final String name;

  /// Name of the generated Dart widget class.
  final String widgetClassName;

  final double canvasWidth;
  final double canvasHeight;
  final int backgroundColor;

  final List<LayerModel> layers;
  final List<TriggerModel> triggers;
  final AssetManifestModel assets;

  SceneModel copyWith({
    String? name,
    String? widgetClassName,
    double? canvasWidth,
    double? canvasHeight,
    int? backgroundColor,
    List<LayerModel>? layers,
    List<TriggerModel>? triggers,
    AssetManifestModel? assets,
  }) {
    return SceneModel(
      name: name ?? this.name,
      widgetClassName: widgetClassName ?? this.widgetClassName,
      canvasWidth: canvasWidth ?? this.canvasWidth,
      canvasHeight: canvasHeight ?? this.canvasHeight,
      backgroundColor: backgroundColor ?? this.backgroundColor,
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
        'canvasWidth': canvasWidth,
        'canvasHeight': canvasHeight,
        'backgroundColor': backgroundColor,
        'assets': assets.toJson(),
        'layers': layers.map((l) => l.toJson()).toList(),
        'triggers': triggers.map((t) => t.toJson()).toList(),
      };

  factory SceneModel.fromJson(Map<String, dynamic> json) => SceneModel(
        name: json['name'] as String? ?? 'Untitled Scene',
        widgetClassName:
            json['widgetClassName'] as String? ?? 'GeneratedSceneWidget',
        canvasWidth: (json['canvasWidth'] as num?)?.toDouble() ?? 800,
        canvasHeight: (json['canvasHeight'] as num?)?.toDouble() ?? 600,
        backgroundColor:
            (json['backgroundColor'] as num?)?.toInt() ?? 0xFFF5F5F5,
        assets: json['assets'] == null
            ? const AssetManifestModel()
            : AssetManifestModel.fromJson(
                json['assets'] as Map<String, dynamic>),
        layers: ((json['layers'] as List?) ?? const [])
            .map((l) => LayerModel.fromJson(l as Map<String, dynamic>))
            .toList(),
        triggers: ((json['triggers'] as List?) ?? const [])
            .map((t) => TriggerModel.fromJson(t as Map<String, dynamic>))
            .toList(),
      );
}
