import Darwin
import Foundation
import SQLite3

private enum Failure: Error { case unsupported, changed, sqlite }
private let offset: Int64 = 4096
private let magic = Data("SQLite format 3\0".utf8)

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
  let stamp: Stamp
  let bytes: Int64
  let methods = UnsafeMutablePointer<sqlite3_io_methods>.allocate(capacity: 1)

  init(fd: Int32, stamp: Stamp) {
    self.fd = fd
    self.stamp = stamp
    self.bytes = stamp.size - offset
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
    guard !Task.isCancelled, (try? Stamp(fd)) == stamp else { return false }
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

  func readDatabase<T>(_ body: (OpaquePointer) throws -> T) throws -> T {
    let name = "glide-mail-" + UUID().uuidString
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
        var deadline = DispatchTime.now().uptimeNanoseconds + 350_000_000
        return try withUnsafeMutablePointer(to: &deadline) { bound in
          sqlite3_progress_handler(
            db, 1000,
            { p in
              guard let p, !Task.isCancelled else { return 1 }
              return DispatchTime.now().uptimeNanoseconds > p.load(as: UInt64.self) ? 1 : 0
            }, bound)
          defer { sqlite3_progress_handler(db, 0, nil, nil) }
          let result = try body(db)
          guard try header() == original, try Stamp(fd) == stamp else { throw Failure.changed }
          return result
        }
      }
    }
  }
}

// Only numeric files inside Chromium's temporary filesystem may be caches.
enum Cache {
  static func files(in base: URL) -> [URL] {
    func numeric(_ url: URL, _ digits: Int) -> [URL] {
      guard (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false else {
        return []
      }
      return
        ((try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil))
        ?? [])
        .filter {
          let s = $0.lastPathComponent.utf8
          return s.count == digits && s.allSatisfy { (48...57).contains($0) }
            && (try? $0.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false
        }
    }
    let files = numeric(base, 3).flatMap {
      numeric($0.appendingPathComponent("t"), 2)
    }.flatMap { numeric($0, 8) }
    // A newer copy supersedes the entire account, including moves to Trash.
    let dates: [(URL, Date)] = files.map { file in
      let values = try? file.resourceValues(forKeys: [.contentModificationDateKey])
      return (file, values?.contentModificationDate ?? Date.distantPast)
    }
    return dates.sorted { lhs, rhs in
      if lhs.1 == rhs.1 { return lhs.0.path > rhs.0.path }
      return lhs.1 > rhs.1
    }.map { $0.0 }
  }

  static func read<T>(_ file: URL, _ body: (OpaquePointer) throws -> T) throws -> T? {
    let fd = open(file.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
    guard fd >= 0 else { throw Failure.unsupported }
    defer { close(fd) }
    let stamp = try Stamp(fd)
    guard stamp.size >= offset + 100 else { return nil }
    let store = Store(fd: fd, stamp: stamp)
    var signature = Data(count: magic.count)
    guard signature.withUnsafeMutableBytes({ store.read($0.baseAddress!, $0.count, 0) }) else {
      throw Failure.changed
    }
    guard signature == magic else { return nil }
    return try store.readDatabase(body)
  }
}
