#!/usr/bin/swift
import Foundation
import CryptoKit
import Darwin

func run() throws {
    let args = Array(CommandLine.arguments.dropFirst())
    guard args.count == 3 || (args.count == 4 && args[0] == "sign") else {
        throw NSError(domain: "用法: update-sign.swift init PRIVATE_KEY PUBLIC_KEY 或 sign PRIVATE_KEY ZIP [PUBLIC_KEY]", code: 1)
    }
    let keyURL = URL(fileURLWithPath: args[1])
    let target = URL(fileURLWithPath: args[2])
    switch args[0] {
    case "init":
        guard !FileManager.default.fileExists(atPath: target.path) else {
            throw CocoaError(.fileWriteFileExists)
        }
        let key = Curve25519.Signing.PrivateKey()
        umask(0o077)
        try key.rawRepresentation.write(to: keyURL, options: .withoutOverwriting)
        try key.publicKey.rawRepresentation.base64EncodedData().write(to: target, options: .withoutOverwriting)
    case "sign":
        let key = try Curve25519.Signing.PrivateKey(rawRepresentation: Data(contentsOf: keyURL))
        if args.count == 4 {
            let publicKey = try Data(contentsOf: URL(fileURLWithPath: args[3]))
            guard Data(base64Encoded: publicKey) == key.publicKey.rawRepresentation else {
                throw NSError(domain: "发行私钥与包内公钥不匹配", code: 1)
            }
        }
        let archive = try Data(contentsOf: target, options: .mappedIfSafe)
        try key.signature(for: archive).base64EncodedData().write(to: target.appendingPathExtension("sig"), options: .atomic)
    default:
        throw NSError(domain: "未知操作", code: 1)
    }
}
do { try run() } catch { FileHandle.standardError.write(Data("\(error)\n".utf8)); exit(1) }
