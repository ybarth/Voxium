// TTSAudioCache.swift
// Voxium – Phase 7 TTS Speech Engine
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AVFoundation
import CryptoKit
import Foundation

// MARK: - TTSAudioCacheError

/// Errors thrown by `TTSAudioCache`.
enum TTSAudioCacheError: Error, Sendable, LocalizedError {
    case cacheDirectoryUnavailable
    case serializationFailed(detail: String)
    case deserializationFailed(detail: String)
    case fileWriteFailed(detail: String)
    case fileReadFailed(detail: String)

    var errorDescription: String? {
        switch self {
        case .cacheDirectoryUnavailable:
            "Cache directory is unavailable"
        case .serializationFailed(let detail):
            "Cache serialization failed: \(detail)"
        case .deserializationFailed(let detail):
            "Cache deserialization failed: \(detail)"
        case .fileWriteFailed(let detail):
            "Cache file write failed: \(detail)"
        case .fileReadFailed(let detail):
            "Cache file read failed: \(detail)"
        }
    }
}

// MARK: - CacheKey

/// Composite key for cache lookups, combining content hash, voice, and rate.
struct CacheKey: Hashable, Sendable {

    /// SHA-256 hash of the source text content.
    let contentHash: String

    /// Voice identifier.
    let voiceIdentifier: String

    /// Speech rate.
    let rate: Float

    /// The filename-safe representation of this key.
    var fileName: String {
        let rateStr = String(format: "%.3f", rate)
        let combined = "\(contentHash)_\(voiceIdentifier)_\(rateStr)"
        // SHA-256 the combined key for a safe filename.
        let data = Data(combined.utf8)
        let hash = SHA256.hash(data: data)
        return hash.compactMap { String(format: "%02x", $0) }.joined()
    }

    /// Creates a cache key from text content, voice, and rate.
    init(text: String, voiceIdentifier: String, rate: Float) {
        let data = Data(text.utf8)
        let hash = SHA256.hash(data: data)
        self.contentHash = hash.compactMap { String(format: "%02x", $0) }.joined()
        self.voiceIdentifier = voiceIdentifier
        self.rate = rate
    }

    /// Creates a cache key with a pre-computed content hash.
    init(contentHash: String, voiceIdentifier: String, rate: Float) {
        self.contentHash = contentHash
        self.voiceIdentifier = voiceIdentifier
        self.rate = rate
    }
}

// MARK: - CacheEntry Metadata

/// Metadata stored alongside cached audio for LRU eviction.
private struct CacheEntryMetadata: Codable {
    var key: String
    var createdAt: Date
    var lastAccessedAt: Date
    var sizeInBytes: Int64
    var sampleRate: Double
    var channelCount: UInt32
    var frameCount: UInt32
    var wordBoundariesJSON: Data
}

// MARK: - TTSAudioCache

/// File-based cache for rendered TTS audio with LRU eviction.
///
/// Stores `RenderedSpeech` as raw PCM data files plus JSON metadata in the
/// Application Support directory. Evicts least-recently-used entries when
/// the cache exceeds a configurable size limit (default 500 MB).
final class TTSAudioCache: @unchecked Sendable {

    // MARK: – Configuration

    /// Maximum cache size in bytes. Default: 500 MB.
    var maxCacheSize: Int64

    /// The cache directory within Application Support.
    private let cacheDirectory: URL

    // MARK: – State

    /// In-memory index of cached entries for fast lookup and LRU tracking.
    private var entryIndex: [String: CacheEntryMetadata] = [:]

    /// Lock for thread-safe access.
    private let lock = NSLock()

    /// File manager instance.
    private let fileManager = FileManager.default

    // MARK: – Init

    /// Creates a cache at the default location within Application Support.
    ///
    /// - Parameter maxCacheSize: Maximum cache size in bytes (default 500 MB).
    init(maxCacheSize: Int64 = 500 * 1024 * 1024) throws {
        self.maxCacheSize = maxCacheSize

        guard let appSupport = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            throw TTSAudioCacheError.cacheDirectoryUnavailable
        }

        self.cacheDirectory = appSupport
            .appendingPathComponent("Voxium", isDirectory: true)
            .appendingPathComponent("TTSCache", isDirectory: true)

        // Ensure directory exists.
        try fileManager.createDirectory(
            at: cacheDirectory,
            withIntermediateDirectories: true
        )

        // Load the in-memory index from disk.
        loadIndex()
    }

    /// Creates a cache at a custom directory (useful for testing).
    init(directory: URL, maxCacheSize: Int64 = 500 * 1024 * 1024) throws {
        self.maxCacheSize = maxCacheSize
        self.cacheDirectory = directory

        try fileManager.createDirectory(
            at: cacheDirectory,
            withIntermediateDirectories: true
        )

        loadIndex()
    }

    // MARK: – Public API

    /// Saves rendered speech to the cache.
    ///
    /// - Parameters:
    ///   - key: The cache key.
    ///   - renderedSpeech: The rendered speech to cache.
    func save(key: CacheKey, renderedSpeech: RenderedSpeech) throws {
        let fileName = key.fileName

        // Serialize word boundaries.
        let encoder = JSONEncoder()
        let boundariesData = try encoder.encode(renderedSpeech.wordBoundaries)

        // Serialize the audio buffer as raw float data.
        let audioData = try serializeAudioBuffer(renderedSpeech.audioBuffer)
        let audioURL = cacheDirectory.appendingPathComponent("\(fileName).pcm")
        let metadataURL = cacheDirectory.appendingPathComponent("\(fileName).meta.json")

        // Write audio data.
        try audioData.write(to: audioURL, options: .atomic)

        // Build metadata.
        let metadata = CacheEntryMetadata(
            key: fileName,
            createdAt: Date(),
            lastAccessedAt: Date(),
            sizeInBytes: Int64(audioData.count),
            sampleRate: renderedSpeech.format.sampleRate,
            channelCount: renderedSpeech.format.channelCount,
            frameCount: renderedSpeech.audioBuffer.frameLength,
            wordBoundariesJSON: boundariesData
        )

        // Write metadata.
        let metadataData = try encoder.encode(metadata)
        try metadataData.write(to: metadataURL, options: .atomic)

        // Update index.
        lock.lock()
        entryIndex[fileName] = metadata
        lock.unlock()

        // Evict if over size limit.
        try evictIfNeeded()
    }

    /// Retrieves rendered speech from the cache.
    ///
    /// - Parameter key: The cache key.
    /// - Returns: The cached `RenderedSpeech`, or `nil` if not found.
    func retrieve(key: CacheKey) -> RenderedSpeech? {
        let fileName = key.fileName

        lock.lock()
        guard var metadata = entryIndex[fileName] else {
            lock.unlock()
            return nil
        }

        // Update last access time.
        metadata.lastAccessedAt = Date()
        entryIndex[fileName] = metadata
        lock.unlock()

        // Persist updated access time.
        updateMetadataAccessTime(fileName: fileName)

        // Read audio data.
        let audioURL = cacheDirectory.appendingPathComponent("\(fileName).pcm")
        guard let audioData = try? Data(contentsOf: audioURL) else { return nil }

        // Reconstruct the audio format.
        guard let format = AVAudioFormat(
            standardFormatWithSampleRate: metadata.sampleRate,
            channels: metadata.channelCount
        ) else { return nil }

        // Reconstruct the buffer.
        guard let buffer = deserializeAudioBuffer(
            data: audioData,
            format: format,
            frameCount: metadata.frameCount
        ) else { return nil }

        // Decode word boundaries.
        let decoder = JSONDecoder()
        guard let boundaries = try? decoder.decode(
            [WordBoundary].self,
            from: metadata.wordBoundariesJSON
        ) else { return nil }

        return RenderedSpeech(
            audioBuffer: buffer,
            wordBoundaries: boundaries,
            format: format
        )
    }

    /// Returns the current total cache size in bytes.
    func cacheSize() -> Int64 {
        lock.lock()
        let total = entryIndex.values.reduce(Int64(0)) { $0 + $1.sizeInBytes }
        lock.unlock()
        return total
    }

    /// Returns the number of cached entries.
    func entryCount() -> Int {
        lock.withLock { entryIndex.count }
    }

    /// Removes all cached entries.
    func clearCache() throws {
        lock.lock()
        let keys = Array(entryIndex.keys)
        entryIndex.removeAll()
        lock.unlock()

        for key in keys {
            let audioURL = cacheDirectory.appendingPathComponent("\(key).pcm")
            let metaURL = cacheDirectory.appendingPathComponent("\(key).meta.json")
            try? fileManager.removeItem(at: audioURL)
            try? fileManager.removeItem(at: metaURL)
        }
    }

    /// Checks if a key exists in the cache.
    func contains(key: CacheKey) -> Bool {
        lock.withLock { entryIndex[key.fileName] != nil }
    }

    // MARK: – Serialization

    /// Serializes an `AVAudioPCMBuffer` to raw float data.
    private func serializeAudioBuffer(_ buffer: AVAudioPCMBuffer) throws -> Data {
        let channelCount = Int(buffer.format.channelCount)
        let frameCount = Int(buffer.frameLength)
        let totalSamples = channelCount * frameCount

        guard let channelData = buffer.floatChannelData else {
            throw TTSAudioCacheError.serializationFailed(detail: "No float channel data")
        }

        // Interleave channels into a single float array.
        var interleaved = [Float](repeating: 0, count: totalSamples)

        for frame in 0 ..< frameCount {
            for channel in 0 ..< channelCount {
                interleaved[frame * channelCount + channel] = channelData[channel][frame]
            }
        }

        return interleaved.withUnsafeBufferPointer { pointer in
            Data(buffer: pointer)
        }
    }

    /// Deserializes raw float data back into an `AVAudioPCMBuffer`.
    private func deserializeAudioBuffer(
        data: Data,
        format: AVAudioFormat,
        frameCount: UInt32
    ) -> AVAudioPCMBuffer? {

        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: frameCount
        ) else { return nil }

        let channelCount = Int(format.channelCount)
        let totalSamples = channelCount * Int(frameCount)

        guard data.count == totalSamples * MemoryLayout<Float>.size else { return nil }

        // De-interleave.
        data.withUnsafeBytes { rawPointer in
            guard let floatPointer = rawPointer.bindMemory(to: Float.self).baseAddress else { return }
            guard let channelData = buffer.floatChannelData else { return }

            for frame in 0 ..< Int(frameCount) {
                for channel in 0 ..< channelCount {
                    channelData[channel][frame] = floatPointer[frame * channelCount + channel]
                }
            }
        }

        buffer.frameLength = frameCount
        return buffer
    }

    // MARK: – Index Management

    /// Loads the in-memory index by scanning the cache directory for metadata files.
    private func loadIndex() {
        guard let contents = try? fileManager.contentsOfDirectory(
            at: cacheDirectory,
            includingPropertiesForKeys: nil
        ) else { return }

        let decoder = JSONDecoder()

        lock.lock()
        for url in contents where url.pathExtension == "json" && url.lastPathComponent.hasSuffix(".meta.json") {
            guard let data = try? Data(contentsOf: url),
                  let metadata = try? decoder.decode(CacheEntryMetadata.self, from: data) else {
                continue
            }
            entryIndex[metadata.key] = metadata
        }
        lock.unlock()
    }

    /// Persists the updated access time for an entry's metadata file.
    private func updateMetadataAccessTime(fileName: String) {
        let metaURL = cacheDirectory.appendingPathComponent("\(fileName).meta.json")

        lock.lock()
        guard let metadata = entryIndex[fileName] else {
            lock.unlock()
            return
        }
        lock.unlock()

        let encoder = JSONEncoder()
        if let data = try? encoder.encode(metadata) {
            try? data.write(to: metaURL, options: .atomic)
        }
    }

    // MARK: – Eviction

    /// Evicts least-recently-used entries until the cache is within the size limit.
    private func evictIfNeeded() throws {
        lock.lock()
        var currentSize = entryIndex.values.reduce(Int64(0)) { $0 + $1.sizeInBytes }

        guard currentSize > maxCacheSize else {
            lock.unlock()
            return
        }

        // Sort entries by last access time (oldest first).
        var sorted = entryIndex.values.sorted { $0.lastAccessedAt < $1.lastAccessedAt }

        var keysToRemove: [String] = []

        while currentSize > maxCacheSize, !sorted.isEmpty {
            let oldest = sorted.removeFirst()
            keysToRemove.append(oldest.key)
            currentSize -= oldest.sizeInBytes
            entryIndex.removeValue(forKey: oldest.key)
        }

        lock.unlock()

        // Delete files.
        for key in keysToRemove {
            let audioURL = cacheDirectory.appendingPathComponent("\(key).pcm")
            let metaURL = cacheDirectory.appendingPathComponent("\(key).meta.json")
            try? fileManager.removeItem(at: audioURL)
            try? fileManager.removeItem(at: metaURL)
        }
    }
}
