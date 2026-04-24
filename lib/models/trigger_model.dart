enum TriggerEvent {
  onAppear,
  onTap,
  onHover,
  externalSignal,
}

extension TriggerEventX on TriggerEvent {
  String get label {
    switch (this) {
      case TriggerEvent.onAppear:
        return 'On Appear';
      case TriggerEvent.onTap:
        return 'On Tap';
      case TriggerEvent.onHover:
        return 'On Hover';
      case TriggerEvent.externalSignal:
        return 'External Signal';
    }
  }
}

enum TriggerAction { playAnimation, stopAnimation }

class TriggerModel {
  const TriggerModel({
    required this.id,
    required this.event,
    required this.targetLayerId,
    required this.animationId,
    this.action = TriggerAction.playAnimation,
    this.signalName,
  });

  final String id;
  final TriggerEvent event;
  final String targetLayerId;
  final String animationId;
  final TriggerAction action;
  final String? signalName;

  TriggerModel copyWith({
    String? id,
    TriggerEvent? event,
    String? targetLayerId,
    String? animationId,
    TriggerAction? action,
    String? signalName,
  }) {
    return TriggerModel(
      id: id ?? this.id,
      event: event ?? this.event,
      targetLayerId: targetLayerId ?? this.targetLayerId,
      animationId: animationId ?? this.animationId,
      action: action ?? this.action,
      signalName: signalName ?? this.signalName,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'event': event.name,
        'targetLayerId': targetLayerId,
        'animationId': animationId,
        'action': action.name,
        if (signalName != null) 'signalName': signalName,
      };

  factory TriggerModel.fromJson(Map<String, dynamic> json) => TriggerModel(
        id: json['id'] as String,
        event: TriggerEvent.values.firstWhere(
          (e) => e.name == json['event'],
          orElse: () => TriggerEvent.onTap,
        ),
        targetLayerId: json['targetLayerId'] as String,
        animationId: json['animationId'] as String,
        action: TriggerAction.values.firstWhere(
          (a) => a.name == json['action'],
          orElse: () => TriggerAction.playAnimation,
        ),
        signalName: json['signalName'] as String?,
      );
}
