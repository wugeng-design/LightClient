# 厂商推送通道配置指南

## ✅ 已完成

- ✅ 已添加厂商推送 SDK 依赖到 `android/app/build.gradle.kts`
- ✅ 支持小米、华为、OPPO、vivo、魅族五大厂商

## 📋 后续配置步骤

### 第一步：在极光开发者平台配置

1. **登录极光推送控制台**
   - 访问：https://www.jiguang.cn/
   - 登录你的极光账号

2. **进入应用配置**
   - 找到你的应用（AppKey: `c1b5a8ca873592d19dded846`）
   - 进入"应用设置" → "厂商推送"

3. **配置各厂商推送参数**

#### 小米推送
- 需要在小米开放平台申请：https://dev.mi.com/console/appservice/push.html
- 获取：`小米 AppId`、`小米 AppKey`、`小米 AppSecret`
- 在极光控制台填入这些参数

#### 华为推送
- 需要在华为开发者联盟申请：https://developer.huawei.com/consumer/cn/service/josp/agc/index.html
- 获取：`华为 AppId`、`华为 AppSecret`
- 在极光控制台填入这些参数

#### OPPO 推送
- 需要在 OPPO 开放平台申请：https://open.oppomobile.com/
- 获取：`OPPO AppKey`、`OPPO AppSecret`、`OPPO MasterSecret`
- 在极光控制台填入这些参数

#### vivo 推送
- 需要在 vivo 开放平台申请：https://dev.vivo.com.cn/
- 获取：`vivo AppId`、`vivo AppKey`、`vivo AppSecret`
- 在极光控制台填入这些参数

#### 魅族推送
- 需要在魅族开放平台申请：http://open.flyme.cn/
- 获取：`魅族 AppId`、`魅族 AppKey`、`魅族 AppSecret`
- 在极光控制台填入这些参数

---

### 第二步：验证配置

配置完成后，可以通过以下方式验证：

1. **查看极光控制台**
   - 在"厂商推送"页面检查各厂商通道状态
   - 应该显示"已启用"或"配置成功"

2. **查看应用日志**
   - 在不同厂商的手机上运行应用
   - 查看 Talker 日志，应该能看到类似：
     ```
     📬 极光连接成功
     📬 小米推送通道已启用
     ```

3. **测试后台推送**
   - 将应用切到后台
   - **移除白名单**（验证厂商通道是否生效）
   - 发送推送通知
   - 应该能立即收到（即使应用在后台）

---

### 第三步：服务端推送配置

使用厂商通道时，服务端推送需要做以下调整：

#### 推送 API 调用示例

```json
{
  "platform": "android",
  "audience": {
    "registration_id": ["极光 RegistrationID"]
  },
  "notification": {
    "alert": "系统维护通知",
    "android": {
      "alert": "系统将于今晚维护",
      "title": "系统维护通知",
      "extras": {
        "type": "system_notification",
        "notificationId": "39",
        "category": "announcement",
        "priority": 2
      }
    }
  },
  "options": {
    "time_to_live": 86400,
    "apns_production": false,
    // 关键：指定使用厂商通道
    "third_party_channel": {
      "xiaomi": {
        "distribution": "user_define",
        "channel_id": "default"
      },
      "huawei": {
        "distribution": "user_define"
      },
      "oppo": {
        "channel_id": "default"
      }
    }
  }
}
```

**重要参数**：
- `third_party_channel`：指定使用厂商通道
- `distribution: "user_define"`：使用自定义渠道
- 极光会自动根据设备品牌选择对应的厂商通道

---

## 🔍 常见问题

### Q1: 为什么要配置这么多厂商？
**A**: 因为不同品牌的手机使用不同的推送服务：
- 小米手机 → 小米推送
- 华为手机 → 华为推送
- OPPO 手机 → OPPO 推送
- vivo 手机 → vivo 推送
- 魅族手机 → 魅族推送
- 其他手机 → 极光自有通道

极光会自动识别设备品牌并使用对应的推送通道。

### Q2: 是否必须配置所有厂商？
**A**: 不是必须，但建议至少配置主流厂商（小米、华为、OPPO、vivo），因为这四家占据了国内 Android 市场的大部分份额。

### Q3: 配置后多久生效？
**A**: 通常立即生效。在极光控制台保存配置后，下次推送就会通过厂商通道发送。

### Q4: 如何知道推送是通过哪个通道发送的？
**A**:
1. 在极光控制台的"推送统计"中可以看到各通道的推送数据
2. 在应用日志中可以看到当前启用的通道

### Q5: 厂商通道有什么限制吗？
**A**:
- **推送频率限制**：各厂商对推送频率有限制，避免频繁推送
- **消息格式限制**：部分厂商对消息内容和格式有要求
- **应用资质要求**：某些厂商需要应用通过审核才能使用推送服务

### Q6: 不配置厂商通道会怎样？
**A**:
- 应用在前台时推送正常
- 应用在后台时推送可能被系统限制（就像你现在遇到的问题）
- 需要用户手动加入白名单才能正常接收后台推送

---

## 📊 效果对比

| 场景 | 未配置厂商通道 | 已配置厂商通道 |
|------|--------------|--------------|
| 应用在前台 | ✅ 正常 | ✅ 正常 |
| 应用在后台（白名单） | ✅ 正常 | ✅ 正常 |
| 应用在后台（非白名单） | ❌ 无法接收 | ✅ **正常接收** |
| 应用被杀死 | ❌ 无法接收 | ✅ **正常接收** |
| 用户体验 | ⭐⭐ 需要手动设置 | ⭐⭐⭐⭐⭐ 无感知 |
| 推送到达率 | 60-70% | 95%+ |

---

## 🚀 下一步

### 立即测试（当前配置）
```bash
# 编译新版本（已包含厂商通道 SDK）
flutter build apk --debug

# 安装到设备
flutter install
```

### 完整启用厂商通道
1. 按照"第一步"在极光控制台配置各厂商参数
2. 等待配置生效（通常立即生效）
3. 测试后台推送

### 验证成功标志
- ✅ 应用在后台（非白名单）也能立即收到推送
- ✅ 应用被完全杀死后也能收到推送
- ✅ 推送到达率显著提升

---

## 📚 参考资料

- [极光推送厂商通道文档](https://docs.jiguang.cn/jpush/client/Android/android_3rd/)
- [小米推送接入指南](https://dev.mi.com/console/doc/detail?pId=230)
- [华为推送接入指南](https://developer.huawei.com/consumer/cn/doc/development/HMSCore-Guides/android-integrating-sdk-0000001050040084)
- [OPPO 推送接入指南](https://open.oppomobile.com/wiki/doc#id=10704)
- [vivo 推送接入指南](https://dev.vivo.com.cn/documentCenter/doc/365)

---

## 💡 提示

**当前状态**：
- ✅ SDK 依赖已添加
- ⏳ 等待在极光控制台配置厂商参数
- ⏳ 配置完成后即可享受系统级推送服务

**估计时间**：
- 申请厂商推送资质：1-3 个工作日（首次申请）
- 配置参数到极光：10-20 分钟
- 测试验证：5 分钟

**优先级建议**：
1. 先配置小米和华为（市场份额最大）
2. 再配置 OPPO 和 vivo
3. 最后配置魅族（如果有需要）
