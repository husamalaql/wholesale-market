import 'package:flutter/material.dart';

/// يعرض أيقونات Material المضمّنة في Flutter مع توحيد الحجم واللون.
class AppSvgIcon extends StatelessWidget {
  const AppSvgIcon({
    super.key,
    required this.name,
    this.size = 24,
    this.color,
    this.semanticLabel,
    this.useColorFilter = true,
  });

  final String name;
  final double size;
  final Color? color;
  final String? semanticLabel;
  final bool useColorFilter;

  /// يربط أسماء الأيقونات المستخدمة في الواجهات بأيقونات Material ثابتة.
  static const Map<String, IconData> _icons = {
    'drawer-menu': Icons.menu_rounded,
    'drawer-users': Icons.groups_rounded,
    'drawer-truck': Icons.local_shipping_rounded,
    'drawer-coins': Icons.payments_rounded,
    'drawer-boxes': Icons.inventory_2_rounded,
    'drawer-bank': Icons.account_balance_rounded,
    'drawer-user': Icons.person_rounded,
    'drawer-chart': Icons.insert_chart_rounded,
    'drawer-wallet': Icons.account_balance_wallet_rounded,
    'drawer-settings': Icons.settings_rounded,
    'drawer-institution': Icons.store_rounded,
    'drawer-account-catalog': Icons.apps_rounded,
    'drawer-reports': Icons.assessment_rounded,
    'drawer-messages': Icons.forum_rounded,
    'drawer-sms': Icons.sms_rounded,
    'drawer-whatsapp': Icons.chat_rounded,
    'drawer-whatsapp-settings': Icons.cloud_sync_rounded,
    'drawer-report-group': Icons.groups_rounded,
    'drawer-report-account': Icons.account_box_rounded,
    'drawer-report-vehicles': Icons.local_shipping_rounded,
    'drawer-report-trial': Icons.balance_rounded,
    'drawer-report-income': Icons.analytics_rounded,
    'drawer-vehicle-operations': Icons.local_shipping_rounded,
    'drawer-vehicle-register': Icons.local_shipping_rounded,
    'drawer-vehicle-return': Icons.keyboard_return_rounded,
    'drawer-vehicle-closure': Icons.lock_rounded,
    'drawer-sales-operations': Icons.point_of_sale_rounded,
    'drawer-sales-entry': Icons.shopping_cart_rounded,
    'drawer-sales-return': Icons.keyboard_return_rounded,
    'drawer-expenses': Icons.payments_rounded,
    'drawer-truck-expenses': Icons.local_shipping_rounded,
    'drawer-general-expenses': Icons.account_balance_wallet_rounded,
    'drawer-vouchers': Icons.description_rounded,
    'drawer-receipts': Icons.call_received_rounded,
    'drawer-journals': Icons.book_rounded,
    'drawer-chevron-left': Icons.chevron_left_rounded,
    'drawer-chevron-right': Icons.chevron_right_rounded,
    'drawer-chevron-down': Icons.expand_more_rounded,
    'drawer-edit': Icons.edit_rounded,
    'drawer-logout': Icons.logout_rounded,
    'drawer-arrow-right': Icons.arrow_forward_rounded,
    'people': Icons.groups_rounded,
    'truck': Icons.local_shipping_rounded,
    'coins': Icons.payments_rounded,
    'package': Icons.inventory_2_rounded,
    'landmark': Icons.account_balance_rounded,
    'user': Icons.person_rounded,
    'trending-up': Icons.trending_up_rounded,
    'wallet': Icons.account_balance_wallet_rounded,
    'arrow-right': Icons.arrow_forward_rounded,
    'arrow-left': Icons.arrow_back_rounded,
    'chevron-left': Icons.chevron_left_rounded,
    'angle': Icons.chevron_right_rounded,
    'pencil': Icons.edit_rounded,
    'save': Icons.save_rounded,
    'table': Icons.table_chart_rounded,
    'file-pdf': Icons.picture_as_pdf_rounded,
    'file-excel': Icons.description_rounded,
    'trash': Icons.delete_outline_rounded,
    'plus': Icons.add_rounded,
    'store': Icons.store_rounded,
    'lock': Icons.lock_rounded,
    'unlock': Icons.lock_open_rounded,
    'fingerprint': Icons.fingerprint_rounded,
    'smartphone': Icons.smartphone_rounded,
    'settings': Icons.settings_rounded,
    'account-catalog': Icons.table_chart_rounded,
    'logout': Icons.logout_rounded,
    'sliders': Icons.tune_rounded,
    'search': Icons.search_rounded,
    'close': Icons.close_rounded,
    'calendar': Icons.calendar_month_rounded,
    'edit': Icons.edit_rounded,
  };

  @override
  Widget build(BuildContext context) => Icon(
        _icons[name] ?? Icons.help_outline_rounded,
        size: size,
        color: color ?? IconTheme.of(context).color,
        semanticLabel: semanticLabel,
      );
}
