import AVFoundation

/// 효과음. 무음 스위치를 따르고, 듣고 있던 음악은 끊지 않는다.
/// 소리 파일은 scripts/make_sounds.py가 만든다.
@MainActor
enum Sounds {
    enum Effect: String, CaseIterable {
        /// 카드 뒤집기
        case flip
        /// 말 놓기
        case place
        /// 마지막 3초
        case tick
        /// 깬 단계에 도장
        case stamp
        case win, lose
    }

    static let settingKey = "soundOn"

    static var isOn: Bool { UserDefaults.standard.object(forKey: settingKey) as? Bool ?? true }

    private static var players: [Effect: AVAudioPlayer] = [:]

    /// 첫 소리가 늦지 않도록 앱을 켤 때 미리 읽어 둔다
    static func prepare() {
        guard players.isEmpty else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        for effect in Effect.allCases {
            guard let url = Bundle.main.url(forResource: effect.rawValue, withExtension: "wav"),
                  let player = try? AVAudioPlayer(contentsOf: url) else { continue }
            player.prepareToPlay()
            players[effect] = player
        }
    }

    static func play(_ effect: Effect, after delay: TimeInterval = 0) {
        guard isOn else { return }
        prepare()
        guard let player = players[effect] else { return }
        player.stop()
        player.currentTime = 0
        if delay > 0 {
            player.play(atTime: player.deviceCurrentTime + delay)
        } else {
            player.play()
        }
    }
}
