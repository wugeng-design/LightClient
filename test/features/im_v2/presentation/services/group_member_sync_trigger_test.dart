import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/presentation/services/group_member_sync_trigger.dart';

void main() {
  group('GroupMemberSyncTrigger', () {
    group('disabled mode', () {
      test('should be created in disabled state', () {
        final trigger = GroupMemberSyncTrigger.disabled();

        expect(trigger.getDebugStatus()['enabled'], false);
      });

      test('should ignore queueMemberSync when disabled', () {
        final trigger = GroupMemberSyncTrigger.disabled();

        // Should not throw
        trigger.queueMemberSync('group@conference.domain');

        expect(trigger.getDebugStatus()['pendingGroups'], 0);
      });

      test('should ignore queueMemberSync with memberBareJid when disabled', () {
        final trigger = GroupMemberSyncTrigger.disabled();

        // Should not throw
        trigger.queueMemberSync(
          'group@conference.domain',
          memberBareJid: 'user@domain',
        );

        expect(trigger.getDebugStatus()['pendingGroups'], 0);
      });
    });

    group('getDebugStatus', () {
      test('should return correct initial status for disabled trigger', () {
        final trigger = GroupMemberSyncTrigger.disabled();
        final status = trigger.getDebugStatus();

        expect(status['enabled'], false);
        expect(status['pendingGroups'], 0);
        expect(status['syncingGroups'], 0);
        expect(status['throttledGroups'], 0);
        expect(status['failedGroups'], 0);
        expect(status['knownMissingMembers'], 0);
        expect(status['knownMissingGroups'], 0);
      });
    });

    group('resetSyncState', () {
      test('should not throw for disabled trigger', () {
        final trigger = GroupMemberSyncTrigger.disabled();

        // Should not throw
        trigger.resetSyncState('group@conference.domain');
      });
    });

    group('clearKnownMissingMembers', () {
      test('should not throw for disabled trigger', () {
        final trigger = GroupMemberSyncTrigger.disabled();

        // Should not throw
        trigger.clearKnownMissingMembers('group@conference.domain');
      });
    });

    group('getKnownMissingMembersForGroup', () {
      test('should return null for disabled trigger', () {
        final trigger = GroupMemberSyncTrigger.disabled();

        final result = trigger.getKnownMissingMembersForGroup('group@conference.domain');

        expect(result, isNull);
      });
    });

    group('dispose', () {
      test('should clean up resources', () {
        final trigger = GroupMemberSyncTrigger.disabled();

        // Should not throw
        trigger.dispose();

        final status = trigger.getDebugStatus();
        expect(status['pendingGroups'], 0);
        expect(status['syncingGroups'], 0);
        expect(status['knownMissingMembers'], 0);
      });
    });
  });
}
