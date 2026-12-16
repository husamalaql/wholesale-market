import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../accounts/data/accounts_repository.dart';

/// يعرض روابط التنقل داخل قائمة يسارية مع إبقاء محتوى القائمة باتجاه RTL.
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
    'customers': 'drawer-users',
    'suppliers': 'drawer-truck',
    'currencies': 'drawer-coins',
    'items': 'drawer-boxes',
    'cash_boxes': 'drawer-bank',
    'employees': 'drawer-user',
    'revenues': 'drawer-chart',
    'expenses': 'drawer-wallet',
    'warehouses': 'drawer-warehouse',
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

  /// يرسم زر القائمة بأبعاد وألوان وأيقونات موحدة.
  Widget _item({
    required String label,
    required String icon,
    required VoidCallback onTap,
    Color color = AppColors.drawerIcon,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Material(
          color: AppColors.drawerItemBackground,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 54,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    AppSvgIcon(name: icon, size: 22, color: color),
                    const SizedBox(width: 12),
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
                      name: 'drawer-chevron-left',
                      size: 19,
                      color: AppColors.drawerIcon,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final photo = widget.user?['photo'];
    return Directionality(
      // يثبت موضع درج التنقل على يسار الشاشة حتى مع واجهة RTL.
      textDirection: TextDirection.ltr,
      child: Drawer(
        backgroundColor: Colors.white,
        child: Directionality(
          textDirection: TextDirection.rtl,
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
                          radius: 27,
                          backgroundColor:
                              AppColors.drawerItemBackground,
                          backgroundImage: photo is List
                              ? MemoryImage(
                                  Uint8List.fromList(photo.cast<int>()),
                                )
                              : null,
                          child: photo is List
                              ? null
                              : const AppSvgIcon(
                                  name: 'drawer-user',
                                  size: 27,
                                  color: AppColors.drawerIcon,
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
                                  color: AppColors.textPrimary,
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
                          name: 'drawer-edit',
                          size: 19,
                          color: AppColors.drawerIcon,
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFE8ECE9)),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        if (!_showSetup) ...[
                          _item(
                            label: 'تهيئة الحسابات',
                            icon: 'drawer-settings',
                            onTap: () => setState(() => _showSetup = true),
                          ),
                          _item(
                            label: 'تسجيل مركبة',
                            icon: 'drawer-truck',
                            onTap: () => _closeAndRun(widget.onOpenVehicle),
                          ),
                          _item(
                            label: 'تسجيل المبيعات',
                            icon: 'drawer-boxes',
                            onTap: () => _closeAndRun(widget.onOpenSales),
                          ),
                        ] else ...[
                          _item(
                            label: 'رجوع إلى القائمة الرئيسية',
                            icon: 'drawer-arrow-right',
                            onTap: () => setState(() => _showSetup = false),
                          ),
                          for (var index = 0;
                              index < AccountType.all.length;
                              index++)
                            Builder(
                              builder: (context) {
                                final type = AccountType.all[index];
                                return _item(
                                  label: _names[type.table] ?? type.label,
                                  icon: _icons[type.table] ?? 'drawer-boxes',
                                  onTap: () => _closeAndRun(
                                    () => widget.onOpenAccount(type),
                                  ),
                                );
                              },
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFE8ECE9)),
                _item(
                  label: 'الإعدادات',
                  icon: 'drawer-settings',
                  onTap: () => _closeAndRun(widget.onOpenSettings),
                ),
                _item(
                  label: 'الخروج',
                  icon: 'drawer-logout',
                  color: AppColors.error,
                  onTap: () => _closeAndRun(widget.onLogout),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
