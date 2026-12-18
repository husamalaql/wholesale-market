import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_styles.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../accounts/data/accounts_repository.dart';

/// يعرض روابط التنقل في درج جانبي بصفوف متناسقة وعناصر فرعية قابلة للطي.
class DashboardDrawer extends StatefulWidget {
  const DashboardDrawer({
    super.key,
    required this.user,
    required this.onEditProfile,
    required this.onOpenSettings,
    required this.onLogout,
    required this.onOpenVehicle,
    required this.onOpenVehicleReturn,
    required this.onOpenVehicleClosure,
    required this.onOpenTruckExpenses,
    required this.onOpenGeneralExpenses,
    required this.onOpenSales,
    required this.onOpenSalesReturn,
    required this.onOpenInstitution,
    required this.onOpenAccount,
    required this.onOpenReceipts,
    required this.onOpenJournals,
    required this.onOpenReport,
    required this.onOpenSms,
    required this.onOpenWhatsapp,
    required this.onOpenWhatsappSettings,
  });

  final Map<String, Object?>? user;
  final VoidCallback onEditProfile;
  final VoidCallback onOpenSettings;
  final VoidCallback onLogout;
  final VoidCallback onOpenVehicle;
  final VoidCallback onOpenVehicleReturn;
  final VoidCallback onOpenVehicleClosure;
  final VoidCallback onOpenTruckExpenses;
  final VoidCallback onOpenGeneralExpenses;
  final VoidCallback onOpenSales;
  final VoidCallback onOpenSalesReturn;
  final VoidCallback onOpenInstitution;
  final ValueChanged<AccountType> onOpenAccount;
  final VoidCallback onOpenReceipts;
  final VoidCallback onOpenJournals;
  final ValueChanged<String> onOpenReport;
  final VoidCallback onOpenSms;
  final VoidCallback onOpenWhatsapp;
  final VoidCallback onOpenWhatsappSettings;

  @override
  State<DashboardDrawer> createState() => _DashboardDrawerState();
}

class _DashboardDrawerState extends State<DashboardDrawer> {
  bool _showSetup = false;
  bool _showVehicleOperations = false;
  bool _showSalesOperations = false;
  bool _showExpenses = false;
  bool _showVouchers = false;
  bool _showReports = false;
  bool _showMessages = false;

  static const _icons = <String, String>{
    'customers': 'drawer-users',
    'suppliers': 'drawer-truck',
    'items': 'drawer-boxes',
    'cash_boxes': 'drawer-bank',
    'employees': 'drawer-user',
    'revenues': 'drawer-chart',
    'expenses': 'drawer-wallet',
  };

  static const _names = <String, String>{
    'customers': 'العملاء',
    'suppliers': 'الموردون',
    'items': 'الأصناف',
    'cash_boxes': 'الصناديق',
    'employees': 'الموظفون',
    'revenues': 'الإيرادات',
    'expenses': 'المصروفات',
  };

  void _closeAndRun(VoidCallback action) {
    Navigator.of(context).pop();
    action();
  }

  /// يرسم صفاً موحداً مع فاصل سفلي، ويصغّر الصفوف التابعة لقسم التهيئة.
  Widget _item({
    required String label,
    required String icon,
    required VoidCallback onTap,
    bool subItem = false,
    bool expanded = false,
    bool expandable = false,
    bool destructive = false,
  }) {
    final foreground = destructive ? Colors.white : AppColors.textPrimary;
    final iconColor = destructive ? Colors.white : AppColors.drawerIcon;
    return Material(
      color: destructive ? AppColors.error : Colors.white,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: subItem ? 43 : 54),
          padding: EdgeInsetsDirectional.only(
            start: subItem ? 34 : 16,
            end: 16,
            top: subItem ? 5 : 7,
            bottom: subItem ? 5 : 7,
          ),
          decoration: BoxDecoration(
            border: destructive
                ? null
                : const Border(
                    bottom: BorderSide(color: Color(0xFFE5EAE7), width: 1),
                  ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                height: 28,
                child: Center(
                  child: AppSvgIcon(
                    name: icon,
                    size: subItem ? 18 : 22,
                    color: iconColor,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: foreground,
                    fontSize: AppStyles.fontSize,
                    fontWeight: subItem ? FontWeight.w500 : FontWeight.w700,
                  ),
                ),
              ),
              if (expandable)
                AppSvgIcon(
                  name: expanded ? 'drawer-chevron-down' : 'drawer-chevron-right',
                  size: 19,
                  color: iconColor,
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.user?['photo'];
    return Padding(
      padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Drawer(
        width: 260,
        backgroundColor: AppColors.dashboardBar,
        elevation: 16,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadiusDirectional.only(
            topEnd: Radius.circular(18),
            bottomEnd: Radius.circular(18),
          ),
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Material(
                  color: AppColors.dashboardBar,
                  child: InkWell(
                  onTap: () => _closeAndRun(widget.onEditProfile),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 27,
                          backgroundColor: Colors.white.withValues(alpha: .14),
                          backgroundImage: photo is List
                              ? MemoryImage(
                                  Uint8List.fromList(photo.cast<int>()),
                                )
                              : null,
                          child: photo is List
                              ? null
                              : const AppSvgIcon(
                                  name: 'drawer-user',
                                  size: 25,
                                  color: AppColors.dashboardBarIcon,
                                ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (widget.user?['username'] ?? '')
                                    .toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: AppStyles.fontSize,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                (widget.user?['job'] ?? '').toString(),
                                style: const TextStyle(
                                  color: AppColors.dashboardBarIcon,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const AppSvgIcon(
                          name: 'drawer-edit',
                          size: 20,
                          color: AppColors.dashboardBarIcon,
                        ),
                      ],
                    ),
                  ),
                ),
                ),
                const Divider(height: 1, color: Color(0xFFE5EAE7)),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        _item(
                          label: 'بيانات المؤسسة أو الوكالة',
                          icon: 'drawer-institution',
                          onTap: () => _closeAndRun(widget.onOpenInstitution),
                        ),
                        _item(
                          label: 'الحسابات و الاصناف',
                          icon: 'drawer-account-catalog',
                          expandable: true,
                          expanded: _showSetup,
                          onTap: () => setState(() => _showSetup = !_showSetup),
                        ),
                        if (_showSetup)
                          for (final type in AccountType.all)
                            _item(
                              label: _names[type.table] ?? type.label,
                              icon: _icons[type.table] ?? 'drawer-boxes',
                              subItem: true,
                              onTap: () => _closeAndRun(
                                () => widget.onOpenAccount(type),
                              ),
                            ),
                        _item(
                          label: 'عمليات تسجيل المركبات',
                          icon: 'drawer-vehicle-operations',
                          expandable: true,
                          expanded: _showVehicleOperations,
                          onTap: () => setState(() =>
                              _showVehicleOperations = !_showVehicleOperations),
                        ),
                        if (_showVehicleOperations) ...[
                          _item(
                            label: 'تسجيل المركبة',
                            icon: 'drawer-vehicle-register',
                            subItem: true,
                            onTap: () => _closeAndRun(widget.onOpenVehicle),
                          ),
                          _item(
                            label: 'مردود المركبة',
                            icon: 'drawer-vehicle-return',
                            subItem: true,
                            onTap: () => _closeAndRun(widget.onOpenVehicleReturn),
                          ),
                          _item(
                            label: 'إقفال المركبة',
                            icon: 'drawer-vehicle-closure',
                            subItem: true,
                            onTap: () => _closeAndRun(widget.onOpenVehicleClosure),
                          ),
                        ],
                        _item(
                          label: 'عمليات تسجيل المبيعات',
                          icon: 'drawer-sales-operations',
                          expandable: true,
                          expanded: _showSalesOperations,
                          onTap: () => setState(() =>
                              _showSalesOperations = !_showSalesOperations),
                        ),
                        if (_showSalesOperations) ...[
                          _item(
                            label: 'تسجيل المبيعات',
                            icon: 'drawer-sales-entry',
                            subItem: true,
                            onTap: () => _closeAndRun(widget.onOpenSales),
                          ),
                          _item(
                            label: 'مرتجع المبيعات',
                            icon: 'drawer-sales-return',
                            subItem: true,
                            onTap: () => _closeAndRun(widget.onOpenSalesReturn),
                          ),
                        ],
                        _item(
                          label: 'المصروفات',
                          icon: 'drawer-expenses',
                          expandable: true,
                          expanded: _showExpenses,
                          onTap: () => setState(() => _showExpenses = !_showExpenses),
                        ),
                        if (_showExpenses) ...[
                          _item(
                            label: 'مصروفات مركبة',
                            icon: 'drawer-truck-expenses',
                            subItem: true,
                            onTap: () => _closeAndRun(widget.onOpenTruckExpenses),
                          ),
                          _item(
                            label: 'مصروفات عامة',
                            icon: 'drawer-general-expenses',
                            subItem: true,
                            onTap: () => _closeAndRun(widget.onOpenGeneralExpenses),
                          ),
                        ],
                        _item(
                          label: 'السندات',
                          icon: 'drawer-vouchers',
                          expandable: true,
                          expanded: _showVouchers,
                          onTap: () => setState(() => _showVouchers = !_showVouchers),
                        ),
                        if (_showVouchers) ...[
                          _item(
                            label: 'المقبوضات',
                            icon: 'drawer-receipts',
                            subItem: true,
                            onTap: () => _closeAndRun(widget.onOpenReceipts),
                          ),
                          _item(
                            label: 'القيود',
                            icon: 'drawer-journals',
                            subItem: true,
                            onTap: () => _closeAndRun(widget.onOpenJournals),
                          ),
                        ],
                        _item(
                          label: 'الرسائل',
                          icon: 'drawer-messages',
                          expandable: true,
                          expanded: _showMessages,
                          onTap: () => setState(() => _showMessages = !_showMessages),
                        ),
                        if (_showMessages) ...[
                          _item(
                            label: 'رسائل SMS',
                            icon: 'drawer-sms',
                            subItem: true,
                            onTap: () => _closeAndRun(widget.onOpenSms),
                          ),
                          _item(
                            label: 'رسائل WhatsApp',
                            icon: 'drawer-whatsapp',
                            subItem: true,
                            onTap: () => _closeAndRun(widget.onOpenWhatsapp),
                          ),
                          _item(
                            label: 'إعداد ربط WhatsApp',
                            icon: 'drawer-whatsapp-settings',
                            subItem: true,
                            onTap: () => _closeAndRun(widget.onOpenWhatsappSettings),
                          ),
                        ],
                        _item(
                          label: 'التقارير',
                          icon: 'drawer-reports',
                          expandable: true,
                          expanded: _showReports,
                          onTap: () => setState(() => _showReports = !_showReports),
                        ),
                        if (_showReports) ...[
                          _item(
                            label: 'تقارير مجموعة حسابات',
                            icon: 'drawer-report-group',
                            subItem: true,
                            onTap: () => _closeAndRun(() => widget.onOpenReport('group')),
                          ),
                          _item(
                            label: 'تقرير حساب',
                            icon: 'drawer-report-account',
                            subItem: true,
                            onTap: () => _closeAndRun(() => widget.onOpenReport('account')),
                          ),
                          _item(
                            label: 'تقارير مركبات',
                            icon: 'drawer-report-vehicles',
                            subItem: true,
                            onTap: () => _closeAndRun(() => widget.onOpenReport('vehicles')),
                          ),
                          _item(
                            label: 'ميزان المراجعة',
                            icon: 'drawer-report-trial',
                            subItem: true,
                            onTap: () => _closeAndRun(() => widget.onOpenReport('trial')),
                          ),
                          _item(
                            label: 'مركز الدخل',
                            icon: 'drawer-report-income',
                            subItem: true,
                            onTap: () => _closeAndRun(() => widget.onOpenReport('income')),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFE5EAE7)),
                _item(
                  label: 'الإعدادات',
                  icon: 'drawer-settings',
                  onTap: () => _closeAndRun(widget.onOpenSettings),
                ),
                _item(
                  label: 'تسجيل الخروج',
                  icon: 'drawer-logout',
                  destructive: true,
                  onTap: () => _closeAndRun(widget.onLogout),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}
