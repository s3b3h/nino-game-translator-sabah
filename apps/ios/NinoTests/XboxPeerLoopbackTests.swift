// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import CoreVideo
import WebRTC
import XCTest
@testable import Nino

/// Gerçek WebRTC ile uçtan uca: aynı süreçteki bir gönderici sahte görüntü yollar, `WebRTCXboxPeer` kareleri almalı.
/// 4.5.4'te görüntü parçası yalnız kurulumda yerel değişkendi; kurulum bitince silinip alıcıyı söküyordu ve Xbox'tan
/// ses gelse de hiç kare gelmiyordu (28 Kasım, 14 iPhone'un günlüğünde "ilk kare" hiç yok).
final class XboxPeerLoopbackTests: XCTestCase {
    private final class Sender: NSObject, RTCPeerConnectionDelegate, @unchecked Sendable {
        let lock = NSLock()
        var candidates: [RTCIceCandidate] = []
        func peerConnection(_ p: RTCPeerConnection, didChange s: RTCSignalingState) {}
        func peerConnection(_ p: RTCPeerConnection, didAdd s: RTCMediaStream) {}
        func peerConnection(_ p: RTCPeerConnection, didRemove s: RTCMediaStream) {}
        func peerConnectionShouldNegotiate(_ p: RTCPeerConnection) {}
        func peerConnection(_ p: RTCPeerConnection, didChange s: RTCIceConnectionState) {}
        func peerConnection(_ p: RTCPeerConnection, didChange s: RTCIceGatheringState) {}
        func peerConnection(_ p: RTCPeerConnection, didGenerate c: RTCIceCandidate) { lock.withLock { candidates.append(c) } }
        func peerConnection(_ p: RTCPeerConnection, didRemove c: [RTCIceCandidate]) {}
        func peerConnection(_ p: RTCPeerConnection, didOpen d: RTCDataChannel) {}
    }

    func testPeerReceivesVideoFramesAfterInit() async throws {
        let decoded = Counter()
        let peer = try WebRTCXboxPeer(playAudio: false) { _ in decoded.increment() }
        defer { peer.close() }

        let factory = RTCPeerConnectionFactory(encoderFactory: RTCDefaultVideoEncoderFactory(),
                                               decoderFactory: RTCDefaultVideoDecoderFactory())
        let config = RTCConfiguration()
        config.sdpSemantics = .unifiedPlan
        let delegate = Sender()
        let none = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        let sender = try XCTUnwrap(factory.peerConnection(with: config, constraints: none, delegate: delegate))
        defer { sender.close() }
        let source = factory.videoSource()
        let track = factory.videoTrack(with: source, trackId: "v")

        let offer = try await peer.makeOffer()
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            sender.setRemoteDescription(RTCSessionDescription(type: .offer, sdp: offer)) { e in e.map { c.resume(throwing: $0) } ?? c.resume() }
        }
        let video = try XCTUnwrap(sender.transceivers.first { $0.mediaType == .video })
        var error: NSError?
        video.setDirection(.sendOnly, error: &error)
        video.sender.track = track
        let answer: RTCSessionDescription = try await withCheckedThrowingContinuation { c in
            sender.answer(for: none) { d, e in d.map { c.resume(returning: $0) } ?? c.resume(throwing: e ?? NSError(domain: "answer", code: 1)) }
        }
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            sender.setLocalDescription(answer) { e in e.map { c.resume(throwing: $0) } ?? c.resume() }
        }
        try await peer.acceptAnswer(answer.sdp)

        for c in await peer.localCandidates(timeout: 5) {
            guard let line = c.line else { continue }
            _ = await withCheckedContinuation { (k: CheckedContinuation<Bool, Never>) in
                sender.add(RTCIceCandidate(sdp: line, sdpMLineIndex: c.sdpMLineIndex, sdpMid: c.sdpMid)) { k.resume(returning: $0 == nil) }
            }
        }
        try await Task.sleep(for: .seconds(1))
        let theirs = delegate.lock.withLock { delegate.candidates }
        _ = await peer.addRemoteCandidates(theirs.map { XboxCandidate(candidate: $0.sdp, sdpMid: $0.sdpMid, sdpMLineIndex: $0.sdpMLineIndex) })

        // Sahte kamera: 8 sn boyunca saniyede 30 düz renkli kare.
        let capturer = RTCVideoCapturer(delegate: source)
        var pixel: CVPixelBuffer?
        CVPixelBufferCreate(nil, 320, 240, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, nil, &pixel)
        let buffer = RTCCVPixelBuffer(pixelBuffer: try XCTUnwrap(pixel))
        for i in 0..<240 where peer.decodedFrames == 0 || i < 30 {
            let frame = RTCVideoFrame(buffer: buffer, rotation: ._0, timeStampNs: Int64(i) * 33_000_000)
            source.capturer(capturer, didCapture: frame)
            try await Task.sleep(for: .milliseconds(33))
        }
        XCTAssertGreaterThan(peer.decodedFrames, 0, "Xbox alıcısına hiç görüntü karesi ulaşmadı")
        XCTAssertGreaterThan(decoded.value, 0, "kare resme çevrilip okumaya verilmedi")
    }
    /// Xbox "KickByNewSession" deyince (başka cihaz yayını aldı) yeniden denenmez; her deneme ötekini atıyor, TV'de
    /// "uzaktan oynatma başladı/durdu" döngüsü oluyordu (27–28 Kasım iPhone günlükleri).
    func testKickByNewSessionEndsWithoutRetry() {
        let kick = #"{"content":"{\"reason\":\"KickByNewSession\"}","cv":"x","id":"{1}","target":"/streaming/sessionLifetimeManagement/serverInitiatedDisconnect","type":"Message"}"#
        XCTAssertEqual(XboxChannelMessages.serverDisconnectReason(kick), "KickByNewSession")
        XCTAssertNil(XboxChannelMessages.serverDisconnectReason(#"{"content":"","target":"/streaming/touchcontrols/showtitledefault","type":"Message"}"#))
        var plan = XboxSessionPlan()
        _ = plan.begin(); _ = plan.opened()
        _ = plan.observed(XboxStreamState(response: ["state": "Provisioned"]), at: 0)
        XCTAssertTrue(plan.firstFrame(at: 1))
        XCTAssertEqual(plan.fail(.takenOver, at: 200), .end(.takenOver))
        XCTAssertEqual(XboxText.session(.takenOver, willRetry: false), L("xbox.session.takenover"))
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var value: Int { lock.withLock { count } }
    func increment() { lock.withLock { count += 1 } }
}
