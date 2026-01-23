/// IM Domain Events
///
/// These events represent business-level occurrences in the IM system.
/// Events are immutable notifications - database is the source of truth.
///
/// Usage:
/// ```dart
/// import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
///
/// // Use exhaustive switch pattern matching
/// switch (event) {
///   case MessageReceived(:final message):
///     print('New message: ${message.body}');
///   case ChatStateChanged(:final jid, :final state):
///     print('$jid is ${state.name}');
///   // ... handle all event types
/// }
/// ```
library;

import 'package:arise_edx/features/im_v2/core/events/im_event_base.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/xmpp/xmpp_reconnect_manager.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';
import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';

// All event types are part of this library
part 'message_events.dart';
part 'conversation_events.dart';
part 'connection_events.dart';
part 'group_events.dart';
part 'contact_events.dart';
part 'presence_events.dart';
part 'discovery_events.dart';
part 'media_events.dart';
part 'pubsub_events.dart';
part 'advanced_events.dart';
part 'user_events.dart';

/// Base class for all IM domain events
///
/// Sealed class hierarchy enables:
/// - Exhaustive pattern matching (compiler checks all cases)
/// - Type-safe event handling
/// - Clear event contracts
///
/// All events are immutable and carry:
/// - [timestamp]: When the event occurred
/// - [eventType]: Runtime type name for logging
///
/// Note: IMEvent extends IMEventBase (Core layer) to maintain
/// proper layer separation. Core layer (EventBus) depends only
/// on IMEventBase, not on domain events.
sealed class IMEvent extends IMEventBase {
  /// When the event occurred
  @override
  DateTime get timestamp;

  /// Event type name for logging/debugging
  @override
  String get eventType => runtimeType.toString();
}
