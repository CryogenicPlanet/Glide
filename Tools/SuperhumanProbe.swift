// swift Tools/SuperhumanProbe.swift           # synthetic only
// swift Tools/SuperhumanProbe.swift --local   # adds aggregate-only local search
import Darwin
import Foundation
import SQLite3

private enum Failure: Error { case unsupported, changed, sqlite, fixture }
private let offset: Int64 = 4096
private let magic = Data("SQLite format 3\0".utf8)
private let name = "glide-mail-probe"

private struct Stamp: Equatable {
  let device: dev_t, inode: ino_t, size: off_t
  let modified: timespec, changed: timespec

  init(_ fd: Int32) throws {
    var s = stat()
    guard fstat(fd, &s) == 0, s.st_mode & S_IFMT == S_IFREG else { throw Failure.unsupported }
    device = s.st_dev
    inode = s.st_ino
    size = s.st_size
    modified = s.st_mtimespec
    changed = s.st_ctimespec
  }

  static func == (a: Stamp, b: Stamp) -> Bool {
    a.device == b.device && a.inode == b.inode && a.size == b.size
      && a.modified.tv_sec == b.modified.tv_sec && a.modified.tv_nsec == b.modified.tv_nsec
      && a.changed.tv_sec == b.changed.tv_sec && a.changed.tv_nsec == b.changed.tv_nsec
  }
}

// Open just one database at a time. SQLite only receives a dummy filename.
// No sidecars, write access, extension loading or temporary disk databases.
private final class Store {
  let fd: Int32
  let stamp: Stamp?
  let fixture: Data?
  let bytes: Int64
  let methods = UnsafeMutablePointer<sqlite3_io_methods>.allocate(capacity: 1)

  init(fd: Int32, stamp: Stamp? = nil, fixture: Data? = nil) {
    self.fd = fd
    self.stamp = stamp
    self.fixture = fixture
    self.bytes = (stamp?.size ?? Int64(fixture?.count ?? 0)) - offset
    var io = sqlite3_io_methods()
    io.iVersion = 1
    io.xClose = { _ in SQLITE_OK }
    io.xRead = { file, buffer, n, pos in
      guard let file, let buffer, n >= 0, pos >= 0 else { return SQLITE_IOERR }
      let store = Store.owner(file)
      if pos > store.bytes - Int64(n) {
        memset(buffer, 0, Int(n))
        return SQLITE_IOERR | (2 << 8)  // SQLITE_IOERR_SHORT_READ
      }
      return store.read(buffer, Int(n), pos) ? SQLITE_OK : SQLITE_IOERR
    }
    io.xFileSize = { file, size in
      guard let file, let size else { return SQLITE_IOERR }
      size.pointee = Store.owner(file).bytes
      return SQLITE_OK
    }
    io.xWrite = { _, _, _, _ in SQLITE_READONLY }
    io.xTruncate = { _, _ in SQLITE_READONLY }
    io.xSync = { _, _ in SQLITE_READONLY }
    io.xLock = { _, _ in SQLITE_OK }
    io.xUnlock = { _, _ in SQLITE_OK }
    io.xCheckReservedLock = { _, result in
      result?.pointee = 0
      return SQLITE_OK
    }
    io.xFileControl = { _, _, _ in SQLITE_NOTFOUND }
    io.xSectorSize = { _ in 4096 }
    io.xDeviceCharacteristics = { _ in SQLITE_IOCAP_IMMUTABLE }
    methods.initialize(to: io)
  }
  deinit {
    methods.deinitialize(count: 1)
    methods.deallocate()
  }

  // Second word of SQLite's allocated file object is a borrowed Store pointer.
  static func owner(_ file: UnsafeMutablePointer<sqlite3_file>) -> Store {
    let pointer = UnsafeRawPointer(file).load(
      fromByteOffset: MemoryLayout<sqlite3_file>.stride, as: UnsafeMutableRawPointer.self)
    return Unmanaged<Store>.fromOpaque(pointer).takeUnretainedValue()
  }

  func read(_ buffer: UnsafeMutableRawPointer, _ count: Int, _ pos: Int64) -> Bool {
    if let fixture {
      fixture.copyBytes(
        to: buffer.assumingMemoryBound(to: UInt8.self),
        from: Int(offset + pos)..<(Int(offset + pos) + count))
      return true
    }
    guard let stamp, (try? Stamp(fd)) == stamp else { return false }
    return pread(fd, buffer, count, offset + pos) == count
  }

  func header() throws -> Data {
    var data = Data(count: 100)
    guard bytes >= 100,
      data.withUnsafeMutableBytes({ raw in
        guard let base = raw.baseAddress else { return false }
        return read(base, 100, 0)
      }), data.starts(with: magic), data[18] == 1, data[19] == 1,
      data[24..<28] == data[92..<96]
    else { throw Failure.unsupported }
    let page = Int64(data[16]) * 256 + Int64(data[17])
    let pages = data[28..<32].reduce(Int64(0)) { $0 * 256 + Int64($1) }
    guard (512...32768).contains(page), page.nonzeroBitCount == 1, page * pages == bytes
    else { throw Failure.unsupported }
    return data
  }

  func search() throws -> Measurement {
    let original = try header()
    guard var vfs = sqlite3_vfs_find(nil)?.pointee else { throw Failure.sqlite }
    vfs.szOsFile = Int32(
      MemoryLayout<sqlite3_file>.stride + MemoryLayout<UnsafeMutableRawPointer>.stride)
    vfs.pAppData = Unmanaged.passUnretained(self).toOpaque()
    vfs.xOpen = { vfs, _, file, flags, result in
      guard flags & SQLITE_OPEN_MAIN_DB != 0, flags & SQLITE_OPEN_READONLY != 0,
        let context = vfs?.pointee.pAppData, let file
      else { return SQLITE_CANTOPEN }
      let store = Unmanaged<Store>.fromOpaque(context).takeUnretainedValue()
      UnsafeMutableRawPointer(file).storeBytes(
        of: context, toByteOffset: MemoryLayout<sqlite3_file>.stride,
        as: UnsafeMutableRawPointer.self)
      file.pointee.pMethods = UnsafePointer(store.methods)
      result?.pointee = SQLITE_OPEN_READONLY
      return SQLITE_OK
    }
    vfs.xDelete = { _, _, _ in SQLITE_READONLY }
    vfs.xAccess = { _, _, _, result in
      result?.pointee = 0
      return SQLITE_OK
    }
    vfs.xDlOpen = nil
    return try name.withCString { label in
      vfs.zName = label
      return try withUnsafeMutablePointer(to: &vfs) { ptr in
        guard sqlite3_vfs_register(ptr, 0) == SQLITE_OK else { throw Failure.sqlite }
        defer { sqlite3_vfs_unregister(ptr) }
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2("glide-probe", &db, SQLITE_OPEN_READONLY, label) == SQLITE_OK,
          let db, sqlite3_db_readonly(db, "main") == 1,
          sqlite3_exec(
            db, "PRAGMA query_only=ON; PRAGMA temp_store=MEMORY; PRAGMA trusted_schema=OFF;", nil,
            nil, nil) == SQLITE_OK
        else { throw Failure.sqlite }
        var deadline = DispatchTime.now().uptimeNanoseconds + 1_000_000_000
        return try withUnsafeMutablePointer(to: &deadline) { bound in
          sqlite3_progress_handler(
            db, 1000,
            { p in
              guard let p else { return 1 }
              return DispatchTime.now().uptimeNanoseconds > p.load(as: UInt64.self) ? 1 : 0
            }, bound)
          defer { sqlite3_progress_handler(db, 0, nil, nil) }
          let start = DispatchTime.now().uptimeNanoseconds
          let hits = try searchCount(db)
          let middle = DispatchTime.now().uptimeNanoseconds
          let repeatHits = try searchCount(db)
          let end = DispatchTime.now().uptimeNanoseconds
          guard hits == repeatHits, try header() == original,
            stamp == nil || (try? Stamp(fd)) == stamp
          else { throw Failure.changed }
          return Measurement(hits: hits, first: middle - start, warm: end - middle)
        }
      }
    }
  }
}

private struct Measurement {
  let hits: Int, first: UInt64, warm: UInt64
}

// Return only a bounded count. No SQL result containing a subject, address, or
// thread identifier ever enters the host process as a Swift value.
private func searchCount(_ db: OpaquePointer) throws -> Int {
  let sql = """
    SELECT count(*) FROM (
      SELECT 1 FROM thread_search
      JOIN threads t ON t.thread_id = thread_search.thread_id
      WHERE thread_search MATCH ? AND t.in_spam_trash = 0
      LIMIT 50
    )
    """
  var statement: OpaquePointer?
  defer { sqlite3_finalize(statement) }
  guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK,
    sqlite3_stmt_readonly(statement) == 1,
    sqlite3_bind_text(
      statement, 1, "meeting", -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
      == SQLITE_OK,
    sqlite3_step(statement) == SQLITE_ROW
  else { throw Failure.sqlite }
  return Int(sqlite3_column_int(statement, 0))
}

private func test() throws {
  var db: OpaquePointer?
  defer { sqlite3_close(db) }
  let fixture = """
    CREATE TABLE threads(thread_id TEXT PRIMARY KEY, in_spam_trash INTEGER);
    CREATE VIRTUAL TABLE thread_search USING fts3(thread_id, subject, content, tokenize=porter);
    INSERT INTO threads VALUES ('a',0),('b',1),('c',0),('d',0);
    INSERT INTO thread_search VALUES ('a','meeting',''),('b','meeting',''),('c','','meeting'),('d','','unrelated'),('missing','meeting','');
    """
  guard sqlite3_open(":memory:", &db) == SQLITE_OK,
    sqlite3_exec(db, fixture, nil, nil, nil) == SQLITE_OK
  else { throw Failure.fixture }
  var count: Int64 = 0
  guard let data = sqlite3_serialize(db, "main", &count, 0) else { throw Failure.fixture }
  defer { sqlite3_free(data) }
  var wrapped = Data(count: Int(offset))
  wrapped.append(data, count: Int(count))
  guard try Store(fd: -1, fixture: wrapped).search().hits == 2 else { throw Failure.fixture }
  wrapped[Int(offset) + 18] = 2
  guard (try? Store(fd: -1, fixture: wrapped).search()) == nil else { throw Failure.fixture }
}

private func local() {
  let base = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
    "Library/Application Support/Superhuman/File System")
  func numeric(_ url: URL, _ digits: Int) -> [URL] {
    ((try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? [])
      .filter {
        let s = $0.lastPathComponent.utf8
        return s.count == digits && s.allSatisfy { (48...57).contains($0) }
          && $0.resolvingSymlinksInPath().path == $0.path
      }
  }
  let files = numeric(base, 3).flatMap { numeric($0.appendingPathComponent("t"), 2) }.flatMap {
    numeric($0, 8)
  }
  let start = DispatchTime.now().uptimeNanoseconds
  var hits = 0
  var searched = 0
  var skipped = 0
  var first: UInt64 = 0
  var warm: UInt64 = 0
  for file in files {
    let fd = open(file.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
    guard fd >= 0 else { continue }
    defer { close(fd) }
    guard let stamp = try? Stamp(fd), stamp.size > offset + 100 else { continue }
    let store = Store(fd: fd, stamp: stamp)
    guard let measurement = try? store.search() else {
      skipped += 1
      continue
    }
    hits += measurement.hits
    searched += 1
    first += measurement.first
    warm += measurement.warm
  }
  let elapsed = DispatchTime.now().uptimeNanoseconds - start
  print("stores=\(searched) skipped=\(skipped) joined_hits=\(hits) cap_per_store=50")
  print(
    String(
      format: "first_ms=%.2f repeat_ms=%.2f total_ms=%.2f", Double(first) / 1e6, Double(warm) / 1e6,
      Double(elapsed) / 1e6))
}

do {
  try test()
  print("Synthetic FTS, join, trash exclusion and WAL rejection passed")
  if CommandLine.arguments.dropFirst().elementsEqual(["--local"]) { local() }
} catch {
  print("Synthetic probe failed")
  exit(1)
}
