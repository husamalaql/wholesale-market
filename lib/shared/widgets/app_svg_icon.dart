import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// يعرض أيقونات SVG مضمّنة لتفادي الاعتماد على خط Material Icons في الواجهات.
class AppSvgIcon extends StatelessWidget {
  const AppSvgIcon({
    super.key,
    required this.name,
    this.size = 24,
    this.color = Colors.black,
    this.semanticLabel,
    this.useColorFilter = true,
  });

  final String name;
  final double size;
  final Color color;
  final String? semanticLabel;
  final bool useColorFilter;

  static const Map<String, String> _paths = {
    'drawer-menu': '<path d="M4 6h16M4 12h16M4 18h16"/>',
    'drawer-users': '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75"/>',
    'drawer-truck': '<path d="M10 17H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h9v13h-2"/><path d="M14 9h4l4 4v4h-2"/><circle cx="7.5" cy="17.5" r="2.5"/><circle cx="17.5" cy="17.5" r="2.5"/>',
    'drawer-coins': '<circle cx="8" cy="8" r="5"/><path d="M8 5v6m-2-4h3m-3 2h4"/><path d="M13 5.5a5 5 0 1 1-5.5 7.9M16 13a5 5 0 0 1 5 5"/>',
    'drawer-boxes': '<path d="m12 3 8 4.5-8 4.5-8-4.5L12 3Z"/><path d="M4 7.5V16l8 5 8-5V7.5M12 12v9"/><path d="m3 12-1 6 7 4m12-10 1 6-7 4"/>',
    'drawer-bank': '<path d="m3 10 9-7 9 7M4 10h16M5 10v9m4-9v9m6-9v9m4-9v9M3 21h18"/>',
    'drawer-user': '<circle cx="12" cy="8" r="4"/><path d="M5 21v-2a7 7 0 0 1 14 0v2"/>',
    'drawer-chart': '<path d="M3 3v18h18"/><path d="m7 14 4-4 4 3 6-7"/>',
    'drawer-wallet': '<rect x="3" y="5" width="18" height="15" rx="2"/><path d="M3 8h18m-5 6h5"/><circle cx="16" cy="14" r=".7"/>',
    'drawer-warehouse': '<path d="m3 9 9-6 9 6v12H3V9Z"/><path d="M7 21v-7h10v7M7 10h.01M12 10h.01M17 10h.01"/>',
    'drawer-settings': '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1-2.8 2.8-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5v.2h-4v-.2a1.7 1.7 0 0 0-1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1-2.8-2.8.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3v-4h.2a1.7 1.7 0 0 0 1.5-1 1.7 1.7 0 0 0-.3-1.8l-.1-.1 2.8-2.8.1.1a1.7 1.7 0 0 0 1.8.3 1.7 1.7 0 0 0 1-1.5V3h4v.2a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1 2.8 2.8-.1.1a1.7 1.7 0 0 0-.3 1.8 1.7 1.7 0 0 0 1.5 1h.2v4h-.2a1.7 1.7 0 0 0-1.5 1Z"/>',
    'drawer-chevron-left': '<path d="m15 18-6-6 6-6"/>',\n    'drawer-chevron-down': '<path d="m6 9 6 6 6-6"/>',
    'drawer-edit': '<path d="m16 4 4 4M4 20l4-.8L19 8a2.1 2.1 0 0 0-3-3L5 16l-1 4Z"/>',
    'drawer-logout': '<path d="M10 17l5-5-5-5m5 5H3"/><path d="M12 3h6a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-6"/>',
    'drawer-arrow-right': '<path d="M19 12H5m7 7-7-7 7-7"/>',
    'people': '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/>',
    'truck': '<path d="M10 17h4V5H2v12h3"/><path d="M14 9h4l4 4v4h-2"/><circle cx="7.5" cy="17.5" r="2.5"/><circle cx="17.5" cy="17.5" r="2.5"/>',
    'coins': '<circle cx="8" cy="8" r="6"/><path d="M18.09 10.37A6 6 0 1 1 10.37 18.09"/><path d="M7 6h2v4H7zM16 14h2v4h-2z"/>',
    'package': '<path d="m12 3 9 5-9 5-9-5 9-5Z"/><path d="M3 8v9l9 5 9-5V8"/><path d="M12 13v9M7.5 5.5l9 5"/>',
    'landmark': '<path d="m3 10 9-7 9 7"/><path d="M4 10h16M5 10v9M9 10v9M15 10v9M19 10v9M3 21h18M2 19h20"/>',
    'user': '<circle cx="12" cy="8" r="4"/><path d="M5 21v-2a7 7 0 0 1 14 0v2"/>',
    'trending-up': '<path d="m3 17 6-6 4 4 8-8"/><path d="M15 7h6v6"/>',
    'wallet': '<rect x="3" y="5" width="18" height="15" rx="2"/><path d="M3 8h18M16 14h5"/><circle cx="16" cy="14" r=".7"/>',
    'warehouse': '<path d="m3 9 9-6 9 6v12H3V9Z"/><path d="M9 21v-7h6v7M7 10h.01M12 10h.01M17 10h.01"/>',
    'arrow-right': '<path d="M5 12h14M12 5l7 7-7 7"/>',
    'chevron-left': '<path d="m15 18-6-6 6-6"/>',
    'angle': '<path d="M9 5l6 7-6 7"/>',
    'pencil': '<path d="m16 4 4 4M4 20l4-.8L19 8a2.12 2.12 0 0 0-3-3L5 16l-1 4Z"/>',
    'save': '<path d="M19 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11l5 5v11a2 2 0 0 1-2 2Z"/><path d="M17 21v-8H7v8M7 3v5h8"/>',
    'table': '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M3 10h18M9 10v10M15 10v10"/>',
    'file-pdf': '<path d="M6 2h8l5 5v15H6a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2Z" fill="#FFF"/><path d="M14 2v6h5" fill="none"/><path d="M4 12h16v8H4z" fill="#D32F2F" stroke="#D32F2F"/><path d="M7 18v-4h1.5a1.2 1.2 0 0 1 0 2.4H7m4 1.6v-4h1a2 2 0 0 1 0 4h-1m4 0v-4h2" stroke="#FFF" stroke-width="1.2"/>',
    'file-excel': '<path d="M6 2h8l5 5v15H6a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2Z" fill="#FFF"/><path d="M14 2v6h5" fill="none"/><path d="M4 12h16v8H4z" fill="#16834A" stroke="#16834A"/><path d="m7 14 3 4m0-4-3 4m6-4h3m-3 2h3m-3 2h3" stroke="#FFF" stroke-width="1.3"/>',
    'trash': '<path d="M3 6h18M8 6V4h8v2M19 6l-1 14H6L5 6M10 11v5M14 11v5"/>',
    'plus': '<path d="M12 5v14M5 12h14"/>',
    'store': '<path d="M3 10h18l-1.5-6h-15L3 10Z"/><path d="M5 10v10h14V10M9 20v-6h6v6M3 10a3 3 0 0 0 6 0 3 3 0 0 0 6 0 3 3 0 0 0 6 0"/>',
    'lock': '<rect x="4" y="10" width="16" height="11" rx="2"/><path d="M8 10V7a4 4 0 1 1 8 0v3M12 14v3"/>',
    'fingerprint': '<path d="M12 11a2 2 0 0 0-2 2c0 3-1 5-2 7M12 7a6 6 0 0 0-6 6c0 2-.3 3.5-1 5M12 3a10 10 0 0 0-10 10M12 7a6 6 0 0 1 6 6c0 3-.5 5.5-1.5 8M12 11a2 2 0 0 1 2 2c0 2.5-.2 4.7-.8 7M20 9a10 10 0 0 1 2 6"/>',
    'smartphone': '<rect x="6" y="2" width="12" height="20" rx="2"/><path d="M11 18h2"/>',
    'settings': '<circle cx="12" cy="12" r="3"/><path d="m19.4 15 .1.1 1.4 1.1-1.4 2.4-1.7-.7a8 8 0 0 1-1.7 1l-.3 1.8h-2.8l-.3-1.8a8 8 0 0 1-1.7-1l-1.7.7-1.4-2.4L7 15a8 8 0 0 1 0-2l-1.4-1.1L7 9.5l1.7.7a8 8 0 0 1 1.7-1l.3-1.8h2.8l.3 1.8a8 8 0 0 1 1.7 1l1.7-.7 1.4 2.4-1.4 1.1a8 8 0 0 1 .2 2Z"/>',
    'account-catalog': '<circle cx="7" cy="6.5" r="2.5"/><path d="M2.5 18v-1a4.5 4.5 0 0 1 9 0v1z"/><rect x="14" y="4" width="8" height="7" rx="1"/><path d="M14 7.5h8M18 4v7"/><rect x="14" y="14" width="8" height="6" rx="1"/><path d="M18 14v6"/>',
    'logout': '<path d="M10 17l5-5-5-5M15 12H3"/><path d="M12 3h6a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-6"/>',
    'sliders': '<path d="M4 21v-7M4 10V3M12 21v-9M12 8V3M20 21v-5M20 12V3"/><path d="M2 14h4M10 8h4M18 16h4"/>',
    'search': '<circle cx="10.8" cy="10.8" r="6.8"/><path d="m16 16 5 5"/>',
    'close': '<path d="m6 6 12 12M18 6 6 18"/>',
    'calendar': '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M16 3v4M8 3v4M3 10h18"/>',
    'edit': '<path d="m4 20 4-.8L19 8a2.1 2.1 0 0 0-3-3L5 16l-1 4Z"/><path d="m14.5 6.5 3 3"/>',
  };

  @override
  Widget build(BuildContext context) {
    final paths = _paths[name];
    assert(paths != null, 'SVG icon is not registered: $name');
    final svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">$paths</svg>';
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
      colorFilter: useColorFilter ? ColorFilter.mode(color, BlendMode.srcIn) : null,
      semanticsLabel: semanticLabel,
    );
  }
}
