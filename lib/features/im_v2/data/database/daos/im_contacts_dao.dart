/// ImContacts DAO
///
/// @deprecated v18: 此 DAO 已废弃，请使用 [VCardsDao]
///
/// 用户信息已分离为：
/// - VCardsDao：XMPP vCard 数据
/// - ApiUsersDao：业务用户信息
///
/// 迁移说明：
/// - ImContactsDao.getByBareJid() → VCardsDao.getByBareJid()
/// - ImContactsDao.getByUid() → ApiUsersDao.getByUid()
/// - ImContactsDao.upsertFromApi() → ApiUsersDao.upsertFromApi()
///
/// 此文件保留用于向后兼容，将在后续版本中删除。
@Deprecated('使用 VCardsDao 和 ApiUsersDao 代替')
library;
