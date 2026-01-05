/// UserProfiles DAO
///
/// @deprecated v18: 此 DAO 已废弃，请使用 AppDatabase 中的 [ApiUsersDao]
///
/// 用户信息已迁移到 AppDatabase：
/// - ApiUsersDao：业务用户信息
/// - VCardsDao：XMPP vCard 数据
///
/// 迁移说明：
/// - UserProfilesDao.get() → ApiUsersDao.getByUid()
/// - UserProfilesDao.upsert() → ApiUsersDao.upsert()
///
/// 此文件保留用于向后兼容，将在后续版本中删除。
@Deprecated('使用 ApiUsersDao 代替')
library;
