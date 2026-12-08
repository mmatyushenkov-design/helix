abstract class SnapshotStore {
  Future<String?> read();
  Future<void> write(String value);
}
