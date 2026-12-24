import 'package:flutter_test/flutter_test.dart';
import 'package:smart_store/src/core/services/data_repository.dart';

void main() {
  test(
      'DataRepository.invalidateInventory marks branch and global caches dirty to bypass stale disk cache',
      () {
    final repo = DataRepository();
    const branch = 'Main Store';

    // Branch-scoped invalidation marks that branch dirty
    repo.invalidateInventory(branch);
    expect(repo.isInventoryDirtyForTest(branch), isTrue);

    // Global invalidation marks any branch (including 'Warehouse' and default) dirty
    repo.invalidateInventory();
    expect(repo.isInventoryDirtyForTest(branch), isTrue);
    expect(repo.isInventoryDirtyForTest('Warehouse'), isTrue);
    expect(repo.isInventoryDirtyForTest(null), isTrue);
  });
}

