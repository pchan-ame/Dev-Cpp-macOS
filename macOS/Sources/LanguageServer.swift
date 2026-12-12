// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

/// Own one clangd per workspace. All framing and request IDs are confined to the worker queue.
final class LanguageServer {
  typealias JSON = [String: Any]
  private let worker = DispatchQueue(label: "devcpp.clangd", qos: .userInitiated)
  private var process: Process?, input = Pipe(), output = Pipe()
  private var buffer = Data(), versions = [String: Int](), sequence = 0
  private var root: URL?, flags = [String]()
  deinit { if process?.isRunning == true { process?.terminate() } }
  private func send(_ fields: JSON) throws {
    var msg = fields
    msg["jsonrpc"] = "2.0"
    let body = try JSONSerialization.data(withJSONObject: msg)
    try input.fileHandleForWriting.write(
      contentsOf: Data("Content-Length: \(body.count)\r\n\r\n".utf8) + body)
  }
  private func readMore() throws {
    let bytes = output.fileHandleForReading.availableData
    guard !bytes.isEmpty else { throw Problem("clangd exited. Check Command Line Tools.") }
    buffer.append(bytes)
  }
  private func receive() throws -> JSON {
    let boundary = Data("\r\n\r\n".utf8)
    while buffer.range(of: boundary) == nil { try readMore() }
    let end = buffer.range(of: boundary)!.upperBound
    let header = String(decoding: buffer[..<end], as: UTF8.self)
    guard
      let line = header.components(separatedBy: "\r\n").first(where: {
        $0.lowercased().hasPrefix("content-length:")
      }), let length = Int(String(line.dropFirst(15)).trim), length >= 0
    else { throw Problem("Invalid clangd response.") }
    while buffer.endIndex - end < length { try readMore() }
    let message = try JSONSerialization.jsonObject(with: buffer[end..<(end + length)])
    buffer.removeSubrange(..<(end + length))
    return message as? JSON ?? [:]
  }
  @discardableResult private func ask(_ method: String, _ params: JSON) throws -> Any {
    sequence += 1
    try send(["method": method, "id": sequence, "params": params])
    while true {
      let msg = try receive()
      if let id = msg["id"], msg["method"] != nil {
        try send(["id": id, "result": NSNull()])
        continue
      }
      guard msg["id"] as? Int == sequence else { continue }
      if let e = msg["error"] as? JSON { throw Problem(e["message"] as? String ?? method) }
      return msg["result"] ?? NSNull()
    }
  }
  private func start(in dir: URL, options: [String]) throws {
    if process?.isRunning == true && dir == root && flags == options { return }
    if process?.isRunning == true { process?.terminate() }
    root = dir
    flags = options
    buffer = Data()
    versions.removeAll()
    input = Pipe()
    output = Pipe()
    let p = Command(
      "/usr/bin/xcrun",
      ["clangd", "--background-index=false", "--enable-config=false", "--log=error"]
    ).process(in: dir)
    p.standardInput = input
    p.standardOutput = output
    p.standardError = FileHandle.nullDevice
    try p.run()
    process = p
    try ask(
      "initialize",
      [
        "processId": ProcessInfo.processInfo.processIdentifier, "rootUri": dir.absoluteString,
        "capabilities": JSON(), "initializationOptions": ["fallbackFlags": options],
      ])
    try send(["method": "initialized", "params": JSON()])
  }
  func query(
    _ method: String, root: URL, file: URL, text: String, line: Int, column: Int, options: [String],
    done: @escaping (Result<Any, Error>) -> Void
  ) {
    worker.async { [self] in
      let result = Result<Any, Error> {
        try start(in: root, options: options)
        let uri = file.absoluteString
        let n = (versions[uri] ?? 0) + 1
        let doc: JSON = ["uri": uri, "version": n]
        if n == 1 {
          var full = doc
          full["text"] = text
          full["languageId"] = file.pathExtension == "c" ? "c" : "cpp"
          try send(["method": "textDocument/didOpen", "params": ["textDocument": full]])
        } else {
          try send([
            "method": "textDocument/didChange",
            "params": ["textDocument": doc, "contentChanges": [["text": text]]],
          ])
        }
        versions[uri] = n
        return try ask(
          "textDocument/" + method,
          ["textDocument": ["uri": uri], "position": ["line": line, "character": column]])
      }
      DispatchQueue.main.async { done(result) }
    }
  }
}
