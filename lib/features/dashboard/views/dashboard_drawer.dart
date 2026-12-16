import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../accounts/data/accounts_repository.dart';

/// يعرض روابط التنقل ويبدل روابط الصفحة الرئيسية بقائمة التهيئة داخل القائمة نفسها.
class DashboardDrawer extends StatefulWidget {
  const DashboardDrawer({
    super.key,
    required this.user,
    required this.onEditProfile,
    required this.onOpenSettings,
    required this.onLogout,
    required this.onOpenVehicle,
    required this.onOpenSales,
    required this.onOpenAccount,
  });

  final Map<String, Object?>? user;
  final VoidCallback onEditProfile;
  final VoidCallback onOpenSettings;
  final VoidCallback onLogout;
  final VoidCallback onOpenVehicle;
  final VoidCallback onOpenSales;
  final ValueChanged<AccountType> onOpenAccount;

  @override
  State<DashboardDrawer> createState() => _DashboardDrawerState();
}

class _DashboardDrawerState extends State<DashboardDrawer> {
  bool _showSetup = false;

  static const _icons = <String, String>{
    'customers': 'people',
    'suppliers': 'truck',
    'currencies': 'coins',
    'items': 'package',
    'cash_boxes': 'landmark',
    'employees': 'user',
    'revenues': 'trending-up',
    'expenses': 'wallet',
    'warehouses': 'warehouse',
  };

  static const _names = <String, String>{
    'customers': 'العملاء',
    'suppliers': 'الموردون',
    'currencies': 'العملات',
    'items': 'الأصناف',
    'cash_boxes': 'الصناديق',
    'employees': 'الموظفون',
    'revenues': 'الإيرادات',
    'expenses': 'المصروفات',
    'warehouses': 'المخازن',
  };

  void _closeAndRun(VoidCallback action) {
    Navigator.of(context).pop();
    action();
  }

  Widget _item({
    required String label,
    required String icon,
    required VoidCallback onTap,
    Color color = AppColors.primary,
  }) =>
      Material(
        color: const Color(0xFFF0F2F0),
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  AppSvgIcon(name: icon, size: 23, color: color),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const AppSvgIcon(
                    name: 'chevron-left',
                    size: 22,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final photo = widget.user?['photo'];
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            InkWell(
              onTap: () => _closeAndRun(widget.onEditProfile),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: AppColors.primary.withValues(alpha: .10),
                      backgroundImage: photo is List
                          ? MemoryImage(Uint8List.fromList(photo.cast<int>()))
                          : null,
                      child: photo is List
                          ? null
                          : const AppSvgIcon(
                              name: 'user',
                              size: 28,
                              color: AppColors.primary,
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (widget.user?['full_name'] ??
                                    widget.user?['username'] ??
                                    '')
                                .toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            (widget.user?['job'] ?? '').toString(),
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const AppSvgIcon(
                      name: 'pencil',
                      size: 19,
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    if (!_showSetup) ...[
                      _item(
                        label: 'تهيئة الحسابات',
                        icon: 'settings',
                        onTap: () => setState(() => _showSetup = true),
                      ),
                      const Divider(height: 1),
                      _item(
                        label: 'تسجيل مركبة',
                        icon: 'truck',
                        onTap: () => _closeAndRun(widget.onOpenVehicle),
                      ),
                      const Divider(height: 1),
                      _item(
                        label: 'تسجيل المبيعات',
                        icon: 'package',
                        onTap: () => _closeAndRun(widget.onOpenSales),
                      ),
                    ] else ...[
                      _item(
                        label: 'رجوع إلى القائمة الرئيسية',
                        icon: 'arrow-right',
                        onTap: () => setState(() => _showSetup = false),
                      ),
                      const Divider(height: 1),
                      for (var index = 0; index < AccountType.all.length; index++) ...[
                        Builder(
                          builder: (context) {
                            final type = AccountType.all[index];
                            return _item(
                              label: _names[type.table] ?? type.label,
                              icon: _icons[type.table] ?? 'package',
                              onTap: () => _closeAndRun(
                                () => widget.onOpenAccount(type),
                              ),
                            );
                          },
                        ),
                        if (index < AccountType.all.length - 1)
                          const Divider(height: 1),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            _item(
              label: 'الإعدادات',
              icon: 'settings',
              onTap: () => _closeAndRun(widget.onOpenSettings),
            ),
            const Divider(height: 1),
            _item(
              label: 'الخروج',
              icon: 'logout',
              color: AppColors.error,
              onTap: () => _closeAndRun(widget.onLogout),
            ),
          ],
        ),
      ),
    );
  }
}
