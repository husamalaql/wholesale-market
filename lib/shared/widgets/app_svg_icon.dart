import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// يعرض ملفات SVG الأصلية من Tabler مع دعم تغيير اللون والحجم من موضع الاستخدام.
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

  // يربط أسماء الأيقونات المستخدمة في الشاشات بملفات SVG المحفوظة محلياً.
  static const Map<String, String> _files = {
    'drawer-menu': 'menu-2',
    'drawer-users': 'users',
    'drawer-truck': 'truck',
    'drawer-coins': 'coins',
    'drawer-boxes': 'package',
    'drawer-bank': 'building-bank',
    'drawer-user': 'user',
    'drawer-chart': 'chart-line',
    'drawer-wallet': 'wallet',
    'drawer-warehouse': 'building-warehouse',
    'drawer-settings': 'settings',
    'drawer-chevron-right': 'chevron-right',
    'drawer-chevron-down': 'chevron-down',
    'drawer-edit': 'pencil',
    'drawer-logout': 'logout',
    'drawer-arrow-right': 'arrow-right',
    'people': 'users',
    'truck': 'truck',
    'coins': 'coins',
    'package': 'package',
    'landmark': 'building-bank',
    'user': 'user',
    'trending-up': 'chart-line',
    'wallet': 'wallet',
    'warehouse': 'building-warehouse',
    'arrow-right': 'arrow-right',
    'arrow-left': 'arrow-left',
    'chevron-left': 'chevron-left',
    'angle': 'chevron-right',
    'pencil': 'pencil',
    'save': 'device-floppy',
    'table': 'table',
    'file-pdf': 'file-type-pdf',
    'file-excel': 'file-type-xls',
    'trash': 'trash',
    'plus': 'plus',
    'store': 'building-store',
    'lock': 'lock',
    'fingerprint': 'fingerprint',
    'smartphone': 'device-mobile',
    'settings': 'settings',
    'account-catalog': 'table',
    'logout': 'logout',
    'sliders': 'adjustments-horizontal',
    'search': 'search',
    'close': 'x',
    'calendar': 'calendar',
    'edit': 'edit',
  };

  @override
  Widget build(BuildContext context) {
    final fileName = _files[name];
    assert(fileName != null, 'SVG icon is not registered: $name');

    // يرث اللون من IconTheme عند عدم تحديد لون خاص للأيقونة.
    final iconColor = color ?? IconTheme.of(context).color ?? Colors.black;
    return SvgPicture.asset(
      'assets/icons/${fileName ?? 'alert-circle'}.svg',
      width: size,
      height: size,
      colorFilter: useColorFilter
          ? ColorFilter.mode(iconColor, BlendMode.srcIn)
          : null,
      semanticsLabel: semanticLabel,
    );
  }
}
