import 'dart:io';
import 'package:home_widget/home_widget.dart';
import '../pantry_item.dart';
import '../pantry_provider.dart';
import '../settings_provider.dart';

class WidgetService {
  static String _expiry(PantryItem item) => switch (item.daysUntilExpiry()) {
    < 0 => 'Expired',
    0 => 'Expires today',
    1 => '1 day left',
    final days => '$days days left',
  };

  static Future<void> sync(
    PantryProvider pantry,
    SettingsProvider settings,
  ) async {
    if (!Platform.isAndroid) return;
    final soon =
        pantry.items
            .where((i) => i.daysUntilExpiry() <= settings.useSoonDays)
            .toList()
          ..sort((a, b) => a.effectiveExpiry.compareTo(b.effectiveExpiry));
    final shopping = pantry.shoppingItems.where((i) => !i.isChecked).toList();
    await HomeWidget.saveWidgetData<String>('home', pantry.selectedHomeName);
    await HomeWidget.saveWidgetData<String>(
      'useSoon',
      soon
          .take(5)
          .map(
            (i) =>
                '${i.name} · ${i.amountLabel}\n${i.location} · ${_expiry(i)}',
          )
          .join('\n\n'),
    );
    await HomeWidget.saveWidgetData<String>(
      'shopping',
      shopping
          .take(6)
          .map((i) => '☐ ${i.name} · ${formatAmount(i.quantity)} ${i.unit}')
          .join('\n'),
    );
    await HomeWidget.saveWidgetData<String>(
      'updated',
      'Updated ${DateTime.now().toLocal().toString().substring(0, 16)}',
    );
    await HomeWidget.updateWidget(androidName: 'PantryWidgetProvider');
    await HomeWidget.updateWidget(androidName: 'ShoppingWidgetProvider');
  }
}
