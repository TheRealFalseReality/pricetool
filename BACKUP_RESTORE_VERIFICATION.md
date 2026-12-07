# Backup and Restore Coverage

The Settings page backup includes all five persisted data groups:

- `settings`: electricity cost and hourly wage
- `categories`: category pricing rules, variation names, and price caps
- `products`: product details, every variation and store price/cost, sales totals,
  URLs, category assignment, advertising, and shipping pass-through
- `printers`: the full printer fleet
- `storePresets`: all store fee, shipping, subscription, return, and rounding settings

Product sales are stored as per-product `totalSales` and `totalRevenue` aggregates;
the app does not keep a separate transaction-by-transaction sales history to back up.

Backups are formatted as indented, multi-line JSON. Restore supports older files
that omit newer optional fields through model defaults and seeds missing printer
and store presets. After restore, product prices are recalculated from the restored
pricing configuration.

Run `flutter test test/backup_restore_test.dart` to verify the backup structure,
readability, and inclusion of the persisted data groups.
