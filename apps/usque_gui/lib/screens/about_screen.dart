import 'package:flutter/material.dart';

import '../state/app_controller.dart';

/// 关于页：仅保留免责声明。
class AboutScreen extends StatelessWidget {
  const AboutScreen({required this.controller, super.key});

  final AppController controller;

  static const String _disclaimer = '''
快网 · 免责声明

1. 本软件为第三方开源客户端，与 Cloudflare, Inc. 无任何隶属、关联、赞助或背书关系，亦非其官方产品。「Cloudflare」「WARP」等名称与标识为其各自权利人的商标。

2. 本软件基于开源项目 Usque（github.com/GeorgeXie2333/usque-app）修改而来，遵循其原始开源许可；软件内使用的 BoringSSL、OpenSSL、quiche、smoltcp、OpenVPN3、Mbed TLS、asio 等第三方组件的版权归各自作者所有。

3. 本软件按「现状」提供，不附带任何明示或默示的担保，包括但不限于适销性、特定用途适用性与不侵权担保。作者不对软件的可用性、稳定性、连接速度、数据准确性作任何承诺。

4. 使用本软件即表示你理解并同意：软件所提供的网络连接、代理转发、分流、链式代理等功能，由你自行判断并承担全部风险。因使用或无法使用本软件而产生的任何直接或间接损失（包括但不限于流量费用、账号风险、设备故障、数据丢失、第三方索赔），作者与贡献者不承担任何责任。

5. 本软件不收集、不上传任何个人数据；你创建的配置、订阅地址与凭据仅保存在本机。

6. 你应当确保对软件的使用符合你所在国家或地区的法律法规及你所用网络服务商的条款。禁止将本软件用于任何违法用途。

7. 若你不同意本声明任一条款，请立即停止使用并卸载本软件。''';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('关于快网')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        child: Text(
          _disclaimer,
          style: theme.textTheme.bodyMedium?.copyWith(
            height: 1.6,
            color: theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}
