/// ImMessage Entity 单元测试
import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';

void main() {
  group('ImMessage', () {
    // 基础测试消息
    ImMessage createTestMessage({
      String id = 'msg1',
      String fromJid = 'alice@server',
      String toJid = 'bob@server',
      String body = 'Hello',
      String type = 'chat',
      MessageContentType contentType = MessageContentType.text,
      bool isSentByMe = false,
      bool isRetracted = false,
      String? senderNickname,
      MessageReplyInfo? reply,
    }) {
      return ImMessage(
        id: id,
        fromJid: fromJid,
        toJid: toJid,
        body: body,
        timestamp: DateTime(2025, 1, 1, 12, 0),
        type: type,
        contentType: contentType,
        isSentByMe: isSentByMe,
        isRetracted: isRetracted,
        senderNickname: senderNickname,
        reply: reply,
      );
    }

    group('isGroupMessage', () {
      test('应返回 true 当 type 为 groupchat', () {
        final msg = createTestMessage(type: 'groupchat');
        expect(msg.isGroupMessage, true);
      });

      test('应返回 false 当 type 为 chat', () {
        final msg = createTestMessage(type: 'chat');
        expect(msg.isGroupMessage, false);
      });

      test('应返回 false 当 type 为 normal', () {
        final msg = createTestMessage(type: 'normal');
        expect(msg.isGroupMessage, false);
      });
    });

    group('groupJid', () {
      test('应返回 null 当不是群组消息', () {
        final msg = createTestMessage(type: 'chat');
        expect(msg.groupBareJid, isNull);
      });

      test('应提取群组 JID 从 fromJid', () {
        final msg = createTestMessage(
          type: 'groupchat',
          fromJid: 'room@conference.server/nickname',
        );
        expect(msg.groupBareJid, 'room@conference.server');
      });
    });

    group('senderDisplayName', () {
      test('单聊应返回 fromJid 用户名部分', () {
        final msg = createTestMessage(
          type: 'chat',
          fromJid: 'alice@server',
        );
        expect(msg.senderDisplayName, 'alice');
      });

      test('群聊有昵称应返回昵称', () {
        final msg = createTestMessage(
          type: 'groupchat',
          fromJid: 'room@conference.server/Alice',
          senderNickname: 'Alice',
        );
        expect(msg.senderDisplayName, 'Alice');
      });

      test('群聊无昵称应返回 fromJid 用户名部分', () {
        final msg = createTestMessage(
          type: 'groupchat',
          fromJid: 'room@conference.server',
        );
        expect(msg.senderDisplayName, 'room');
      });
    });

    group('内容类型检查', () {
      test('isFileMessage - 文本消息应返回 false', () {
        final msg = createTestMessage(contentType: MessageContentType.text);
        expect(msg.isFileMessage, false);
      });

      test('isFileMessage - 图片消息应返回 true', () {
        final msg = createTestMessage(contentType: MessageContentType.image);
        expect(msg.isFileMessage, true);
      });

      test('isImageMessage 应正确识别图片', () {
        expect(
          createTestMessage(contentType: MessageContentType.image).isImageMessage,
          true,
        );
        expect(
          createTestMessage(contentType: MessageContentType.text).isImageMessage,
          false,
        );
      });

      test('isDocumentMessage 应正确识别文件', () {
        expect(
          createTestMessage(contentType: MessageContentType.file).isDocumentMessage,
          true,
        );
        expect(
          createTestMessage(contentType: MessageContentType.image).isDocumentMessage,
          false,
        );
      });

      test('isAudioMessage 应正确识别音频', () {
        expect(
          createTestMessage(contentType: MessageContentType.audio).isAudioMessage,
          true,
        );
        expect(
          createTestMessage(contentType: MessageContentType.text).isAudioMessage,
          false,
        );
      });

      test('isVideoMessage 应正确识别视频', () {
        expect(
          createTestMessage(contentType: MessageContentType.video).isVideoMessage,
          true,
        );
        expect(
          createTestMessage(contentType: MessageContentType.text).isVideoMessage,
          false,
        );
      });
    });

    group('displayBody', () {
      test('正常消息应返回原始 body', () {
        final msg = createTestMessage(body: 'Hello World');
        expect(msg.displayBody, 'Hello World');
      });

      test('自己撤回的消息应返回特定文本', () {
        final msg = createTestMessage(
          isRetracted: true,
          isSentByMe: true,
        );
        expect(msg.displayBody, '你撤回了一条消息');
      });

      test('对方撤回的消息应返回特定文本', () {
        final msg = createTestMessage(
          isRetracted: true,
          isSentByMe: false,
        );
        expect(msg.displayBody, '对方撤回了一条消息');
      });
    });

    group('isReplyMessage', () {
      test('有回复信息应返回 true', () {
        final msg = createTestMessage(
          reply: MessageReplyInfo(replyToId: 'original-id'),
        );
        expect(msg.isReplyMessage, true);
      });

      test('无回复信息应返回 false', () {
        final msg = createTestMessage();
        expect(msg.isReplyMessage, false);
      });
    });

    group('toJson/fromJson', () {
      test('应正确序列化基本消息', () {
        final msg = createTestMessage();
        final json = msg.toJson();

        expect(json['id'], 'msg1');
        expect(json['fromJid'], 'alice@server');
        expect(json['toJid'], 'bob@server');
        expect(json['body'], 'Hello');
        expect(json['type'], 'chat');
        expect(json['contentType'], 'text');
      });

      test('应正确反序列化基本消息', () {
        final json = {
          'id': 'msg1',
          'fromJid': 'alice@server',
          'toJid': 'bob@server',
          'body': 'Hello',
          'timestamp': DateTime(2025, 1, 1).millisecondsSinceEpoch,
          'type': 'chat',
          'status': 'sent',
          'contentType': 'text',
        };

        final msg = ImMessage.fromJson(json);
        expect(msg.id, 'msg1');
        expect(msg.fromJid, 'alice@server');
        expect(msg.body, 'Hello');
      });

      test('序列化再反序列化应保持一致', () {
        final original = createTestMessage(
          id: 'test-id',
          body: '测试消息',
          contentType: MessageContentType.image,
        );

        final json = original.toJson();
        final restored = ImMessage.fromJson(json);

        expect(restored.id, original.id);
        expect(restored.body, original.body);
        expect(restored.contentType, original.contentType);
      });

      test('应正确处理可选字段', () {
        final msg = ImMessage(
          id: 'msg1',
          fromJid: 'alice@server',
          toJid: 'bob@server',
          body: 'Hello',
          timestamp: DateTime(2025, 1, 1),
          type: 'chat',
          errorMessage: '发送失败',
          senderNickname: 'Alice',
        );

        final json = msg.toJson();
        expect(json['errorMessage'], '发送失败');
        expect(json['senderNickname'], 'Alice');
      });

      test('应正确序列化媒体信息', () {
        final msg = ImMessage(
          id: 'msg1',
          fromJid: 'alice@server',
          toJid: 'bob@server',
          body: '',
          timestamp: DateTime(2025, 1, 1),
          type: 'chat',
          contentType: MessageContentType.image,
          media: MessageMediaInfo(
            fileUrl: 'https://example.com/image.jpg',
            fileName: 'image.jpg',
            fileSize: 1024,
          ),
        );

        final json = msg.toJson();
        expect(json['media'], isNotNull);
        expect(json['media']['fileUrl'], 'https://example.com/image.jpg');
      });

      test('应正确序列化回复信息', () {
        final msg = createTestMessage(
          reply: MessageReplyInfo(
            replyToId: 'original-id',
            replyToBody: '原始消息',
            replyToSenderName: 'Bob',
          ),
        );

        final json = msg.toJson();
        expect(json['reply'], isNotNull);
        expect(json['reply']['replyToId'], 'original-id');
        expect(json['reply']['replyToBody'], '原始消息');
      });
    });

    group('equality', () {
      test('相同 ID 的消息应相等', () {
        final msg1 = createTestMessage(id: 'same-id', body: 'Hello');
        final msg2 = createTestMessage(id: 'same-id', body: 'World');
        expect(msg1, equals(msg2));
      });

      test('不同 ID 的消息应不相等', () {
        final msg1 = createTestMessage(id: 'id1');
        final msg2 = createTestMessage(id: 'id2');
        expect(msg1, isNot(equals(msg2)));
      });

      test('hashCode 应基于 ID', () {
        final msg1 = createTestMessage(id: 'same-id');
        final msg2 = createTestMessage(id: 'same-id');
        expect(msg1.hashCode, msg2.hashCode);
      });
    });

    group('copyWith', () {
      test('应正确复制并更新字段', () {
        final original = createTestMessage(body: 'Original');
        final copied = original.copyWith(body: 'Updated');

        expect(copied.body, 'Updated');
        expect(copied.id, original.id);
        expect(copied.fromJid, original.fromJid);
      });

      test('不传参数应保持原值', () {
        final original = createTestMessage(
          body: 'Hello',
          contentType: MessageContentType.image,
        );
        final copied = original.copyWith();

        expect(copied.body, original.body);
        expect(copied.contentType, original.contentType);
      });
    });

    group('createdAt', () {
      test('未指定时应使用当前时间', () {
        final before = DateTime.now();
        final msg = ImMessage(
          id: 'msg1',
          fromJid: 'alice@server',
          toJid: 'bob@server',
          body: 'Hello',
          timestamp: DateTime(2025, 1, 1),
          type: 'chat',
        );
        final after = DateTime.now();

        expect(msg.createdAt.isAfter(before.subtract(const Duration(seconds: 1))), true);
        expect(msg.createdAt.isBefore(after.add(const Duration(seconds: 1))), true);
      });

      test('指定时应使用指定值', () {
        final customCreatedAt = DateTime(2024, 6, 1);
        final msg = ImMessage(
          id: 'msg1',
          fromJid: 'alice@server',
          toJid: 'bob@server',
          body: 'Hello',
          timestamp: DateTime(2025, 1, 1),
          type: 'chat',
          createdAt: customCreatedAt,
        );

        expect(msg.createdAt, customCreatedAt);
      });
    });
  });
}
