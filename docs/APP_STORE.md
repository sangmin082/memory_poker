# App Store 제출 정보

App Store Connect에 그대로 붙여 넣을 값. 글자 수 제한은 괄호 안.

대부분은 손으로 넣지 않아도 된다. Actions › **App Store Connect** 워크플로(`scripts/asc_release.py`)를
`apply`로 돌리면 이 문서의 설명·새로운 기능·심사 메모·영어·일본어·중국어 번체 문구, 인앱 결제(이름·가격·판매 국가·심사 스크린샷),
새 버전 생성, 빌드 연결, 연령 등급의 광고 항목을 맞춘다. `inspect`는 지금 상태만 보여 준다.
API로 할 수 없는 **앱 개인정보 보호**, **버전에 인앱 결제 추가**, **심사 제출**만 사람이 한다.

## 앱 정보

| 항목 | 값 |
|---|---|
| 이름 (30) | 기억 포커 |
| 부제 (30) | 16장을 외워 가장 높은 패 만들기 |
| 번들 ID | com.memorypoker.game |
| SKU | com.memorypoker.game |
| 기본 언어 | 한국어 |
| 카테고리 | 게임 › 카드 / 보조: 게임 › 퍼즐 |
| 콘텐츠 권한 | 서드파티 콘텐츠를 포함하지 않음 |
| 연령 등급 | 아래 "연령 등급" 참고 |
| 저작권 | 2026 (본인 이름) |

이름이 이미 쓰이고 있으면 "기억 포커: 16장 암기 대결"처럼 뒤에 말을 붙인다.

### 연령 등급

포커 족보를 쓰지만 돈·칩·베팅이 전혀 없는 암기 게임이다. 설문에서

- **도박 및 콘테스트**: "아니요"
- **시뮬레이션된 도박**: 베팅이 없으므로 "없음"으로 답한다. 심사에서 카드 게임이라는 이유로 문의가 오면
  "드물게/경미함"으로 올리면 된다(등급이 한 단계 올라간다).
- 나머지 항목은 모두 "없음" / "아니요"

## URL

| 항목 | 값 |
|---|---|
| 지원 URL | https://sangmin082.github.io/memory_poker/ |
| 마케팅 URL (선택) | https://sangmin082.github.io/memory_poker/ |
| 개인정보 처리방침 URL | https://sangmin082.github.io/memory_poker/privacy.html |

`docs/`의 HTML을 고쳐 main에 올리면 **Pages** 워크플로가 gh-pages 브랜치로 복사해 위 주소에 반영한다.

## 가격 및 사용 가능 여부

- **무료**, 판매 국가 전체

## 앱 개인정보 보호 (1.1부터 바뀜)

1.1부터 광고(AdMob)가 들어가므로 "데이터를 수집하지 않음"에서 아래로 **바꿔야 한다**.
앱 자체는 수집하지 않고, 수집 주체는 Google 광고 SDK다. Google이 안내하는 표준 신고 항목:

| 데이터 유형 | 용도 | 사용자와 연결 | 추적에 사용 |
|---|---|---|---|
| 식별자 › 기기 ID | 서드파티 광고, 분석 | 예 | 예 |
| 사용 데이터 › 광고 데이터 | 서드파티 광고, 분석 | 예 | 예 |
| 사용 데이터 › 제품 상호 작용 | 서드파티 광고, 분석 | 예 | 아니요 |
| 진단 › 성능 데이터, 충돌 데이터 | 분석 | 아니요 | 아니요 |
| 위치 › 대략적인 위치 | 서드파티 광고 | 예 | 아니요 |

기억의 만찬에 신고한 것과 같은 내용으로 넣으면 된다.
온라인 대전은 방 코드와 고른 칸만 중계 서버로 상대에게 전달하고, 사용자·기기를 식별하는 정보는 보내지 않는다.

## 인앱 결제 (1.1)

App Store Connect › 앱 › 수익화 › 앱 내 구입에서 **비소모성** 상품을 하나 만든다.

| 항목 | 값 |
|---|---|
| 유형 | 비소모성 |
| 참조 이름 | 광고 제거 |
| 제품 ID | com.memorypoker.game.removeads |
| 가격 | 원하는 가격 (예: ₩3,300) |
| 표시 이름 (한국어) | 광고 제거 |
| 설명 (한국어) | 배너와 전면 광고를 없앱니다. |
| 표시 이름 (영어) | Remove Ads |
| 설명 (영어) | Removes banner and full-screen ads. |

- 심사용 스크린샷: UI 테스트 아티팩트의 "31 광고 제거" 화면을 쓰면 된다.
- 첫 인앱 결제는 **앱 버전 1.1의 "앱 내 구입 및 구독" 칸에 추가해서 함께 심사**에 올려야 한다.
- 유료 앱 계약과 은행·세금 정보가 "활성"이어야 판매된다.

## 광고 (1.1)

AdMob에 등록한 실제 ID가 들어 있다.

| 무엇 | 값 | 어디 |
|---|---|---|
| AdMob 앱 ID | ca-app-pub-1063542820867439~4904266210 | `MemoryPoker/Info.plist`의 `GADApplicationIdentifier` |
| 배너 | ca-app-pub-1063542820867439/1545981849 | `MemoryPoker/Monetization/MonetizationConfig.swift` |
| 전면 | ca-app-pub-1063542820867439/2747382876 | 같은 파일 |
| 보상형 | ca-app-pub-1063542820867439/7687563410 | 같은 파일 |

- **본인 광고를 누르지 말 것.** TestFlight 빌드에도 실제 광고가 나온다. AdMob 콘솔 › 설정 › 테스트 기기에
  본인 아이폰을 등록하면 테스트 광고로 바뀐다.
- **app-ads.txt**: AdMob은 App Store에 적힌 개발자 웹사이트의 **도메인 루트**에서 파일을 찾는다.
  마케팅 URL이 `https://sangmin082.github.io/memory_poker/`이면 `https://sangmin082.github.io/app-ads.txt`가
  있어야 하고, 이 파일은 `sangmin082.github.io` 저장소에 둬야 한다. 내용은 기억의 만찬과 같은 한 줄:
  `google.com, pub-1063542820867439, DIRECT, f08c47fec0942fa0`

## 버전 1.0

### 프로모션 텍스트 (170)

```
20초 동안 16장을 외우세요. 카드가 덮이면 공유 카드 3장이 공개됩니다. 기억만으로 2장을 골라 가장 높은 조합을 만드는 쪽이 이깁니다.
```

### 설명 (4000)

```
기억력과 족보 계산이 만나는 카드 게임.

52장 중 16장이 20초 동안 공개됩니다. 무엇이 어디에 있는지 외우세요. 카드가 덮이면 공유 카드 3장이 나옵니다. 이제 기억만으로 2장의 자리에 말을 놓으세요. 고른 2장과 공유 카드 3장, 이 5장으로 더 높은 조합을 만든 쪽이 이깁니다.

공유 카드는 카드가 덮인 뒤에야 공개됩니다. 어떤 카드가 필요해질지 모르니 16장을 전부 외워야 하고, 페어를 보고 풀하우스 자리를 떠올릴 수 있어야 합니다.

■ 오늘의 퍼즐
매일 모두가 같은 16장으로 겨룹니다. 하루 한 번, 다시 하기 없음. 결과를 그림으로 친구에게 보내고 연속 기록을 이어 가세요. Game Center 순위표에서 겨루고, 위젯으로 매일 확인할 수 있습니다.

■ 단계 도전
240단계. 카드 3장으로 가볍게 시작해 16장까지, 여섯 개의 관을 아래에서 위로 오릅니다. 관마다 뒤 20단계는 시간이 절반으로 줄고, 갈수록 목표는 최고의 조합에 가까워집니다. 10단계마다 컴퓨터 보스를 이겨야 다음으로 넘어갑니다. 깬 단계마다 붉은 도장이 찍힙니다.

■ 연습
혼자서 그 판의 '최고의 조합'을 찾아보세요. 공개할 때 가장 높은 조합에 별이 붙어 무엇을 놓쳤는지 바로 알 수 있습니다. 연속 기록에 도전하세요.

■ 컴퓨터 대전
쉬움·보통·어려움 세 상대. 컴퓨터도 사람처럼 카드를 잊거나 헷갈립니다. 난이도가 오를수록 기억력이 좋아집니다. 난이도별 전적이 쌓입니다.

■ 함께 하기
한 기기로 둘이서. 같이 외우고 번갈아 고릅니다. 기기를 넘길 때 앞사람이 놓은 말은 가려집니다.

■ 온라인 대전
'빠른 대전'으로 지금 기다리는 사람과 바로 겨루거나, 방을 만들어 6자리 코드를 친구에게 보내세요. 각자의 기기에서 같은 카드를 동시에 외우고 겨룹니다. 회원 가입은 필요 없습니다.

■ 암기 위반
기억력 대결이니까요. 카드가 공개된 동안 화면을 캡처하면 그 판은 몰수패, 화면 녹화 중에는 카드가 가려집니다.

■ 처음이라면
카드 3장으로 해 보는 튜토리얼로 시작하세요. 스트레이트 플러시부터 하이카드까지, 족보도 예시 카드와 함께 한 장으로 정리했습니다. 포커를 몰라도 괜찮습니다.

■ 공개 시간 조절
10초·20초·30초 중에 고르세요.

■ 힌트와 다시 보기
막막할 때는 힌트를. 연습과 컴퓨터 대전에서 최고의 조합에 들어가는 카드 한 장의 자리를 알려 줍니다. 광고를 보면 카드 16장을 10초 동안 다시 볼 수도 있습니다. 힌트나 다시 보기를 쓴 판은 전적에 넣지 않습니다.

돈이나 칩, 베팅은 없습니다. 오직 기억력 대결입니다.

회원 가입 없음 · 외우는 도중에는 광고 없음 · 광고 제거 구매 가능
```

### 키워드 (100)

```
포커,기억력,암기,카드게임,두뇌게임,족보,홀덤,메모리,집중력,2인용,온라인,퍼즐,트럼프,두뇌훈련,poker,memory
```

### 이 버전의 새로운 기능 (1.4)

```
• 순위와 업적: Game Center에서 오늘의 퍼즐 연속 기록과 단계 별 개수로 겨루세요. 업적 11개도 모아 보세요.
• 위젯: 홈 화면과 잠금 화면에서 오늘의 퍼즐을 했는지, 며칠째인지, 하트가 몇 개인지 볼 수 있습니다.
• 결과 그림: 오늘의 퍼즐 결과를 그림 한 장으로 공유하세요. 카드는 덮여 있어 답은 드러나지 않습니다.
```

### 앱 심사 정보 › 메모

```
Memory Poker is a memory game that uses poker hand rankings. There is no betting, no chips and no currency (real or virtual). No account or sign-in is required.

The app has four tabs at the bottom: "단계" (Stages), "게임" (Play), "대전" (Versus) and "더보기" (More).

Stages tab: a 240-level single-player mode with hearts. Failing or leaving a level costs a heart, hearts refill over time, and a rewarded ad ("광고 보고 +1") can grant one.

Play tab: "오늘의 퍼즐" (Daily Puzzle) is one round per day with the same cards for every player; afterwards it shows the result, streak stats and a share button, and cannot be replayed until the next day. "연습" (Practice) is a solo round and "컴퓨터 대전" (vs Computer) is a game against the AI. Hints ("힌트") appear in Practice and vs Computer while picking cards: 3 are free, after which a rewarded ad grants one. Next to it, "광고 보고 10초 다시 보기" (second look) plays a rewarded ad and then shows the 16 cards again for 10 seconds, once per round.

Versus tab: "함께 하기" (Two Players) is pass-and-play on one device and works offline. "온라인 대전" (Online) is a two-device match: "상대 찾기" (Find an opponent) pairs two devices that are waiting at the same time, or one device taps "새 방 만들기" (New room) to get a 6-character room code and the other enters it and taps "입장" (Join). It needs two devices, so it cannot be tried alone (while searching, "컴퓨터와 하기" offers a game against the computer instead); the only data exchanged is the room code and the picked cells, relayed by our server without being stored.

More tab: stats, card reveal time, "규칙과 족보" (Rules) and "광고 제거" (Remove Ads). The app shows AdMob ads and has one non-consumable in-app purchase, "광고 제거" (com.memorypoker.game.removeads); tapping it shows the purchase and "구매 복원" (Restore Purchase) buttons. The purchase removes the banner and the full-screen ads between rounds; the optional rewarded ads stay available.

How to play: 16 random cards are shown for 20 seconds, then turned face down. Three shared cards are revealed. The player taps 2 of the face-down cards from memory; those 2 cards plus the 3 shared cards form a five-card hand. The higher hand wins. Early stages use fewer cards (from 3).

Because it is a memory game, taking a screenshot while the cards are face up ends that round as a forfeit, and the cards are hidden during screen recording. Screenshots at any other time are unaffected. Tap "카드 공개" (Reveal cards) to start a round; "다 외웠어요" (I've got it) skips the remaining memorization time. The app is localized in Korean, English, Japanese and Traditional Chinese (switch the device language).

On first launch a short 3-card tutorial appears ("건너뛰기" skips it). Reminders are local notifications only, off by default.

New in 1.4: Game Center (2 leaderboards, 11 achievements) opened from "순위와 업적" at the top of the More tab. Signing in to Game Center is optional and is only prompted when that card is tapped; the game works fully without it. A Home Screen / Lock Screen widget shows today's puzzle status, streak and hearts. The Daily Puzzle result can be shared as an image; saving it to Photos asks for add-only permission.
```

- 로그인 필요: 아니요 (데모 계정 없음)
- 연락처: 본인 이름·전화번호·이메일 (심사팀만 봄)

### 빌드

- TestFlight에 올라간 최신 빌드 선택
- 수출 규정 문항은 Info.plist에 `ITSAppUsesNonExemptEncryption = NO`가 있어 묻지 않음

### 스크린샷

- iPhone 6.9" (1320×2868) 6장: Actions → **Store screenshots** 실행 후 아티팩트 `store-screenshots`
  (단계 지도 / 게임 탭 / 16장 외우기 / 말 놓기 / 공개와 승패 / 규칙과 족보, 한국어·영어·일본어·중국어 번체)
- `upload_version`에 버전(예: 1.3)을 적어 실행하면 App Store Connect의 모든 언어 스크린샷을 새것으로 바꾼다
- 6.9"를 올리면 작은 iPhone 크기는 자동으로 축소해 쓰므로 따로 올리지 않아도 됨
- iPad는 지원하지 않으므로 필요 없음

## 영어

| 항목 | 값 |
|---|---|
| 이름 | Memory Poker: 16 Cards |
| 부제 | Memory meets poker hands |

("Memory Poker"는 이미 다른 앱이 써서 등록되지 않았다)

새로운 기능:

```
• Rankings & achievements: compete on Daily Puzzle streaks and stage stars in Game Center, and collect 11 achievements.
• Widgets: see today's puzzle, your streak and your hearts on the Home Screen and Lock Screen.
• Result image: share your Daily Puzzle result as a picture. The cards stay face down, so nothing is spoiled.
```

프로모션 텍스트:

```
Memorize 16 cards in 20 seconds. Then three shared cards appear, and you pick two from memory. The best five-card hand wins.
```

설명:

```
A card game where memory meets poker hands.

Sixteen cards from a 52-card deck are shown for 20 seconds. Memorize what is where. The cards flip face down and three shared cards appear. Now, from memory alone, place markers on two cards. Your two cards plus the three shared cards make your hand — and the higher hand wins.

The shared cards only appear after the board is hidden, so you never know which cards you'll need. Remember all sixteen, and remember where the full house is hiding.

■ Daily Puzzle
Everyone plays the same 16 cards each day. One try, no do-overs. Share your result as a picture and keep your streak alive. Compete in Game Center and check in with the widget.

■ Stages
240 levels. Start with just 3 cards and climb six gates up to 16. In each gate the last 20 levels cut the time in half, and the goal climbs toward the best possible hand. Every 10th level is a computer boss you must beat. Every level you clear gets a red stamp.

■ Practice
Play solo and look for the best possible hand. At the reveal, stars mark the best hand on the board so you can see what you missed. Build a streak.

■ vs Computer
Easy, Normal and Hard. The computer forgets and mixes up cards like a person does; harder levels simply remember better. Your record is kept for each level.

■ Two Players
Pass and play on one device. Memorize together, then pick in turn — the first player's markers are hidden when you hand over the device.

■ Online
Use Quick match to play whoever is waiting right now, or create a room and send the 6-character code to a friend. You both memorize the same cards at the same time and pick on your own devices. No account needed.

■ Memory violations
It's a memory contest: a screenshot while the cards are face up forfeits the round, and cards are hidden during screen recording.

■ New to poker?
Start with a short tutorial that uses just 3 cards. Every hand from straight flush to high card is on one page, with example cards. No poker experience needed.

■ Reveal time
Choose 10, 20 or 30 seconds.

■ Hints and a second look
Stuck? In Practice and vs Computer, a hint shows where one card of the best hand is, and watching an ad lets you see all 16 cards again for 10 seconds. Rounds played with either don't count toward your record.

No money, no chips, no betting — just memory.

No account · No ads while memorizing · Remove Ads available
```

키워드:

```
poker,memory,cards,brain,training,concentration,hand rankings,two player,online,puzzle,holdem
```

## 일본어

| 항목 | 값 |
|---|---|
| 이름 | 記憶ポーカー |
| 부제 | 16枚を覚えて最高の役を作ろう |

새로운 기능:

```
• ランキングと実績: 今日のパズルの連続記録とステージの星の数を、Game Centerで競えます。実績は全部で11個。
• ウィジェット: ホーム画面とロック画面で、今日のパズル、連続記録、ハートの数を確認できます。
• 結果の画像: 今日のパズルの結果を1枚の画像でシェアできます。カードは伏せたままなので、答えはわかりません。
```

프로모션 텍스트:

```
20秒で16枚を覚えましょう。そのあと共有カード3枚が現れます。記憶だけを頼りに2枚を選び、一番高い役を作ったほうが勝ちです。
```

설명:

```
記憶力とポーカーの役が出会うカードゲーム。

52枚のうち16枚が20秒間だけ公開されます。どこに何があるかを覚えましょう。カードが伏せられると、共有カード3枚が現れます。ここからは記憶だけが頼り。2枚の場所にコマを置いてください。選んだ2枚と共有カード3枚、合わせて5枚でより高い役を作ったほうが勝ちです。

共有カードが現れるのは、カードが伏せられたあと。どのカードが必要になるかわからないので、16枚すべてを覚える必要があります。

■ 今日のパズル
毎日、全員が同じ16枚で競います。1日1回、やり直しなし。結果を画像で友だちに送って、連続記録を伸ばしましょう。Game Centerのランキングで競い、ウィジェットで毎日チェックできます。

■ ステージ
全240ステージ。カード3枚から始めて16枚まで、6つの関門を下から上へ登ります。各関門の後半20ステージは時間が半分になり、進むほど目標は最高の役に近づきます。10ステージごとにコンピューターのボスが待っています。クリアしたステージには赤いスタンプが押されます。

■ 練習
ひとりで「最高の役」を探しましょう。公開のときに一番高い役に星が付くので、何を見落としたかがすぐにわかります。

■ コンピューター対戦
やさしい・ふつう・むずかしいの3人の相手。コンピューターも人のようにカードを忘れたり、取り違えたりします。難しいほど記憶力がよくなります。

■ ふたりで遊ぶ
1台のデバイスでふたり対戦。一緒に覚えて、交代で選びます。デバイスを渡すとき、前の人のコマは隠れます。

■ オンライン対戦
「クイック対戦」で待っている人とすぐに対戦するか、ルームを作って6文字のコードを友だちに送りましょう。それぞれのデバイスで、同じカードを同時に覚えて競います。会員登録はいりません。

■ 画面の撮影は反則
記憶力の勝負なので、カードが公開されている間に画面を撮影するとその勝負は負けになります。画面収録中はカードが隠れます。

■ はじめての方へ
カード3枚のチュートリアルから始められます。ストレートフラッシュからハイカードまで、役も例のカード付きで1ページにまとめました。ポーカーを知らなくても大丈夫です。

■ カードを見る時間
10秒・20秒・30秒から選べます。

■ ヒントと見直し
迷ったらヒントを。練習とコンピューター対戦で、最高の役に入るカード1枚の場所を教えます。広告を見ると、16枚を10秒間もう一度見ることもできます。ヒントや見直しを使った勝負は戦績に入りません。

お金もチップもベットもありません。記憶力だけの勝負です。

会員登録なし · 覚えている間は広告なし · 広告の削除を購入可能
```

키워드:

```
ポーカー,記憶力,暗記,トランプ,カードゲーム,脳トレ,神経衰弱,役,集中力,2人,オンライン,パズル,対戦,頭脳,暇つぶし
```

## 중국어 번체

| 항목 | 값 |
|---|---|
| 이름 | 記憶撲克 |
| 부제 | 記住 16 張牌，組出最大牌型 |

새로운 기능:

```
• 排行榜與成就：在 Game Center 比拚每日謎題連續紀錄與闖關星星數，並收集 11 項成就。
• 小工具：在主畫面與鎖定畫面查看今日謎題、連續天數與愛心數。
• 結果圖片：把每日謎題的結果分享成一張圖片。牌都是蓋著的，不會洩漏答案。
```

프로모션 텍스트:

```
用 20 秒記住 16 張牌，接著翻開 3 張公共牌。只靠記憶選出 2 張，組出最大牌型的人獲勝。
```

설명:

```
結合記憶力與撲克牌型的卡牌遊戲。

從 52 張牌中翻開 16 張，只顯示 20 秒。請記住每張牌的位置。牌蓋上後，會翻開 3 張公共牌。接下來只能靠記憶，在 2 張牌的位置放上棋子。你選的 2 張加上 3 張公共牌，用這 5 張組出較大牌型的一方獲勝。

公共牌要等牌蓋上後才會出現。你不知道會需要哪一張，所以 16 張都得記住。

■ 每日謎題
每天大家都用相同的 16 張牌較量。一天一次，不能重來。把結果圖片傳給朋友，延續你的連續紀錄。還能在 Game Center 排行榜上較量，並用小工具每天查看。

■ 闖關挑戰
共 240 關。從 3 張牌開始，一路到 16 張，由下往上攀登六道關門。每道關門的後 20 關時間減半，越往上目標越接近最佳牌型。每 10 關有一位電腦頭目等著你。通過的關卡會蓋上紅色印章。

■ 練習
獨自尋找該局的「最佳牌型」。翻牌時最大的牌型會標上星號，馬上就知道漏看了什麼。

■ 電腦對戰
簡單、普通、困難三位對手。電腦也會像人一樣忘記或記錯牌，難度越高記憶力越好。

■ 雙人同樂
一台裝置兩人玩。一起記牌，輪流選牌。交接裝置時，前一位玩家的棋子會隱藏起來。

■ 線上對戰
用「快速對戰」立即與等待中的玩家較量，或建立房間，把 6 位代碼傳給朋友。各自在自己的裝置上，同時記住相同的牌。不需要註冊帳號。

■ 截圖算違規
這是記憶力的較量。翻牌期間截圖，該局判負；螢幕錄製時牌會被遮住。

■ 第一次玩？
從只有 3 張牌的教學開始。從同花順到高牌，所有牌型都附上範例，整理在同一頁。不懂撲克也沒問題。

■ 翻牌時間
可選 10 秒、20 秒或 30 秒。

■ 提示與重看
卡住時可以使用提示。在練習與電腦對戰中，提示會告訴你最佳牌型中一張牌的位置。觀看廣告還能再看 16 張牌 10 秒。使用提示或重看的牌局不計入戰績。

沒有金錢、籌碼或下注，只有記憶力的較量。

不需註冊 · 記牌時沒有廣告 · 可購買移除廣告
```

키워드:

```
撲克,記憶力,記憶,撲克牌,卡牌,益智,腦力,訓練,牌型,專注力,雙人,線上,謎題,對戰,翻牌
```
