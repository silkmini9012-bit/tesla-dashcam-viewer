class_name FateData
extends RefCounted
## 운명의 주조장 데이터 테이블 (design-spec.md 수치 기준, 미구현 항목은 설명대로 구현)

const SHAPES := [
	{"name":"검","dmg":1.00,"spd":1.00,"ranged":false},
	{"name":"도끼","dmg":1.25,"spd":0.80,"ranged":false},
	{"name":"창","dmg":1.10,"spd":0.95,"ranged":true,"pierce":true},
	{"name":"활","dmg":0.90,"spd":1.25,"ranged":true},
	{"name":"지팡이","dmg":1.05,"spd":1.00,"ranged":true},
	{"name":"망치","dmg":1.45,"spd":0.65,"ranged":false},
	{"name":"낫","dmg":1.15,"spd":1.05,"ranged":true},
	{"name":"건틀릿","dmg":0.85,"spd":1.50,"ranged":false},
]
const ELEMS := [
	{"name":"화염","desc":"폭발","color":Color(1.0,0.42,0.20)},
	{"name":"빙결","desc":"둔화","color":Color(0.55,0.85,1.0)},
	{"name":"번개","desc":"연쇄","color":Color(1.0,0.85,0.30)},
	{"name":"독","desc":"중독","color":Color(0.45,0.95,0.40)},
	{"name":"신성","desc":"회복","color":Color(1.0,0.95,0.70)},
	{"name":"암흑","desc":"흡혈","color":Color(0.72,0.45,1.0)},
	{"name":"바람","desc":"관통","color":Color(0.55,1.0,0.85)},
	{"name":"대지","desc":"충격파","color":Color(0.85,0.62,0.38)},
]
const FATES := [
	{"name":"행운","mult":1.20,"desc":"피해 +20%"},
	{"name":"광폭","mult":1.35,"desc":"피해 +35%"},
	{"name":"수호","mult":1.10,"desc":"주조 시 체력 +30"},
	{"name":"탐욕","mult":1.15,"desc":"주조 시 광석 +40"},
	{"name":"저주","mult":1.60,"desc":"저주 +1, 피해 +60%"},
	{"name":"각성","mult":1.45,"desc":"등급 +1"},
	{"name":"복제","mult":1.25,"desc":"투사체 +1"},
	{"name":"시간","mult":1.20,"desc":"대시 쿨 -30%"},
]
const GRADES := [
	{"name":"일반","mult":1.0,"color":Color(0.81,0.85,0.86)},
	{"name":"고급","mult":1.25,"color":Color(0.24,1.0,0.69)},
	{"name":"희귀","mult":1.6,"color":Color(0.30,0.64,1.0)},
	{"name":"영웅","mult":2.1,"color":Color(0.70,0.53,1.0)},
	{"name":"전설","mult":2.9,"color":Color(1.0,0.71,0.18)},
	{"name":"신화","mult":4.2,"color":Color(1.0,0.28,0.35)},
]
const CLASSES := [
	{"id":"sword","name":"검성","hp":115,"atk":16,"speed":205,"desc":"치명타 +15%, 콤보가 끊기지 않는다"},
	{"id":"guard","name":"수호자","hp":165,"atk":12,"speed":185,"desc":"받는 피해 -25%, 대시 충격파"},
	{"id":"reaper","name":"사신","hp":100,"atk":19,"speed":220,"desc":"처치 흡수, 저주 무기 강화"},
	{"id":"priest","name":"성수","hp":125,"atk":14,"speed":195,"desc":"웨이브마다 회복, 신성 릴 우대"},
	{"id":"mech","name":"기계공","hp":120,"atk":15,"speed":200,"desc":"소환수 해골 기사 1기"},
	{"id":"spirit","name":"신령","hp":105,"atk":17,"speed":235,"desc":"최속 이동, 대시 쿨 절반"},
]
# sprite: 0 slime 1 imp 2 beetle ; move: hop/dash/stomp/strafe/zigzag
const ENEMIES := [
	{"name":"해골 병사","hp":22,"atk":6,"speed":62,"xp":1,"sprite":1,"move":"strafe","scale":0.85,"tint":Color(0.9,0.9,0.95)},
	{"name":"슬라임","hp":30,"atk":5,"speed":48,"xp":1,"sprite":0,"move":"hop","scale":0.9,"tint":Color(1,1,1)},
	{"name":"고블린","hp":18,"atk":8,"speed":92,"xp":2,"sprite":1,"move":"zigzag","scale":0.75,"tint":Color(0.75,1.0,0.7)},
	{"name":"박쥐","hp":14,"atk":7,"speed":118,"xp":2,"sprite":1,"move":"zigzag","scale":0.6,"tint":Color(0.8,0.7,1.0)},
	{"name":"좀비","hp":48,"atk":9,"speed":44,"xp":2,"sprite":2,"move":"stomp","scale":0.95,"tint":Color(0.75,0.95,0.75)},
	{"name":"화염 정령","hp":26,"atk":11,"speed":74,"xp":3,"sprite":0,"move":"hop","scale":0.85,"tint":Color(1.2,0.75,0.55)},
	{"name":"서리 망령","hp":24,"atk":10,"speed":84,"xp":3,"sprite":1,"move":"strafe","scale":0.85,"tint":Color(0.7,0.9,1.2)},
	{"name":"독 거미","hp":28,"atk":12,"speed":96,"xp":3,"sprite":2,"move":"zigzag","scale":0.8,"tint":Color(0.7,1.1,0.6)},
	{"name":"돌 골렘","hp":110,"atk":14,"speed":36,"xp":5,"sprite":2,"move":"stomp","scale":1.25,"tint":Color(0.85,0.85,0.9)},
	{"name":"암흑 기사","hp":80,"atk":16,"speed":70,"xp":6,"sprite":1,"move":"dash","scale":1.05,"tint":Color(0.62,0.55,0.85)},
	{"name":"폭탄 임프","hp":16,"atk":20,"speed":104,"xp":4,"sprite":1,"move":"dash","scale":0.8,"tint":Color(1.25,0.8,0.5)},
	{"name":"황금 슬라임","hp":60,"atk":4,"speed":88,"xp":10,"sprite":0,"move":"hop","scale":0.95,"tint":Color(1.3,1.15,0.55)},
]
const BOSSES := [
	{"name":"갇힌 등불지기","hp":900,"atk":18,"speed":52,"patterns":["charge","summon","radial"],"tint":Color(1.1,0.95,0.7)},
	{"name":"심연의 폭군","hp":2200,"atk":26,"speed":58,"patterns":["radial","charge","summon","wave"],"tint":Color(0.95,0.6,1.15)},
	{"name":"녹슨 대장장이","hp":1600,"atk":22,"speed":55,"patterns":["summon","radial","charge"],"tint":Color(1.15,0.8,0.6)},
	{"name":"별을 먹는 자","hp":3200,"atk":32,"speed":64,"patterns":["charge","radial","wave","summon"],"tint":Color(0.7,0.8,1.25)},
]
const RELICS := [
	{"name":"불사조의 깃털","desc":"치명상 시 체력 40% 부활 1회"},
	{"name":"탐욕의 동전","desc":"광석 +50%"},
	{"name":"광전사의 심장","desc":"체력 30% 이하 공격 +60%"},
	{"name":"시간의 모래","desc":"대시 쿨 -40%"},
	{"name":"흡혈 송곳니","desc":"흡혈 +3%"},
	{"name":"번개의 핵","desc":"타격 20% 연쇄 번개"},
	{"name":"얼음 왕관","desc":"주변 적 상시 둔화"},
	{"name":"독안개 병","desc":"이동 경로 독안개"},
	{"name":"황금 망치","desc":"등급 +1 확률 25%, PERFECT 구간 확대"},
	{"name":"운명의 주사위","desc":"다시 돌리기 +2"},
	{"name":"수호의 부적","desc":"받는 피해 -15%"},
	{"name":"질풍의 장화","desc":"이동속도 +18%"},
	{"name":"피의 제단석","desc":"처치 50회마다 회복 +25"},
	{"name":"별똥별 파편","desc":"6초마다 운석"},
	{"name":"해골 지휘봉","desc":"소환수 +1"},
	{"name":"거울 방패","desc":"피격 시 피해 반사"},
	{"name":"폭발 코어","desc":"처치 시 폭발"},
	{"name":"성스러운 성배","desc":"웨이브 클리어 회복 +15"},
	{"name":"저주받은 인형","desc":"저주 무기 피해 2배"},
	{"name":"복제의 거울","desc":"투사체 +1"},
	{"name":"거인의 벨트","desc":"최대 체력 +40"},
	{"name":"암살자의 단검","desc":"치명타 피해 +80%"},
	{"name":"연금술 플라스크","desc":"경험치 +40%"},
	{"name":"심연의 눈","desc":"약점 피해 +40%"},
	{"name":"용의 비늘","desc":"7초마다 화염 숨결"},
	{"name":"달빛 나침반","desc":"이벤트 보상 등급 상승"},
	{"name":"무한의 주머니","desc":"상인 가격 -30%"},
	{"name":"전쟁 북","desc":"콤보 30마다 공속 폭발"},
	{"name":"영혼 등불","desc":"영혼 +40%"},
	{"name":"균열의 열쇠","desc":"비밀 포탈 확률 상승"},
	{"name":"철벽의 문양","desc":"피격 무적 증가"},
	{"name":"바람의 깃","desc":"대시 거리 +50%"},
	{"name":"대지의 심장","desc":"서 있을수록 공격 상승"},
	{"name":"광기의 가면","desc":"콤보 피해 보너스, 유지 절반"},
	{"name":"최후의 숨결","desc":"체력 1에서 3초 무적 1회"},
	{"name":"왕의 인장","desc":"모든 능력치 +10%"},
]
const PASSIVES := [
	"공격 +12%","최대체력 +25","이동속도 +10%","공격속도 +12%","치명타 +10%",
	"흡혈 +2%","운명 게이지 +30%","투사체 +1","받는 피해 -10%","경험치 +25%",
	"광석 +40%","대시 쿨 -25%","콤보 유지 +2초","재생 +0.6/초","약점 배율 +25%","온도 상승 +20%",
]
const META := [
	{"name":"생명 단련","cost":10,"desc":"최대체력 +10"},
	{"name":"공격 단련","cost":12,"desc":"공격 +5%"},
	{"name":"질풍 단련","cost":10,"desc":"이동속도 +3%"},
	{"name":"수호 각인","cost":14,"desc":"받는 피해 -3%"},
	{"name":"운명 각인","cost":12,"desc":"게이지 충전 +8%"},
	{"name":"탐욕 각인","cost":10,"desc":"광석 +10%"},
	{"name":"영혼 각인","cost":10,"desc":"영혼 +10%"},
	{"name":"대장간 확장","cost":18,"desc":"주조 등급 보너스 확률 +4%"},
]
const ACH := [
	{"name":"첫 출정","desc":"런 1회"},{"name":"심연 입성","desc":"웨이브 5 도달"},
	{"name":"폭군 처치","desc":"보스 1회 처치"},{"name":"학살자","desc":"누적 500처치"},
	{"name":"전설의 주조","desc":"등급 전설 이상"},{"name":"신화 창조","desc":"등급 신화"},
	{"name":"콤보 마스터","desc":"100콤보"},{"name":"수집가","desc":"무기 도감 20종"},
	{"name":"부자","desc":"광석 누적 1000"},{"name":"불사신","desc":"부활 1회"},
	{"name":"정복자","desc":"정복 1회"},{"name":"운명 도둑","desc":"운명 100회 훔치기"},
	{"name":"잭팟","desc":"잭팟 5회"},{"name":"대장장이","desc":"주조 50회"},
	{"name":"탐험가","desc":"이벤트 20회"},{"name":"영혼 수집가","desc":"영혼 누적 500"},
]
const MISSIONS := [
	{"name":"적 100처치","key":"kills","goal":100},{"name":"웨이브 5 도달","key":"wave","goal":5},
	{"name":"주조 3회","key":"forges","goal":3},{"name":"콤보 40","key":"combo","goal":40},
	{"name":"보스 처치 1","key":"boss","goal":1},{"name":"광석 200 획득","key":"ore","goal":200},
]
const LORE := [
	"주조장의 불은 운명을 녹이고, 망치는 그것을 다시 벼린다.",
	"폭군은 별을 삼키려다 자기 그림자에 갇혔다.",
	"숙적은 네가 버린 무기가 아니라, 네가 잃은 무기다.",
	"같은 모양, 같은 속성. 합성은 기억을 겹치는 일이다.",
	"각성은 무기가 주인을 알아보는 순간이다.",
	"잭팟의 종소리는 대장간 전체가 듣는다.",
	"등불지기는 출구를 지키는 것이 아니라 입구를 지킨다.",
	"온도가 오르면 운명도 부드러워진다.",
	"훔친 운명은 절반의 확률로 네 편이 된다.",
	"저주는 강한 무기일수록 정직하게 값을 받는다.",
	"슬롯은 멈추는 자의 것이다. 돌리는 자의 것이 아니다.",
	"황금 슬라임은 도망치는 법만 배웠다.",
	"대장장이의 망치는 녹슬어도 소리는 녹슬지 않는다.",
	"심연의 깊이는 층이 아니라 욕심으로 잰다.",
	"유물은 주인을 고르지 않는다. 버틸 수 있는 자에게 남는다.",
	"콤보는 끊기지 않을 때보다 다시 이을 때 강하다.",
	"용암 층의 열기는 거짓말을 태운다.",
	"얼음 층에서는 발소리마저 얼어붙는다.",
	"폭풍 층의 번개는 약점을 먼저 때린다.",
	"마지막 웨이브 너머에는 또 다른 주조장이 있다.",
]
const EVENTS := [
	{"name":"떠돌이 상인","desc":"그림자 속에서 상인이 손짓한다.","opts":["광석 30 — 유물","광석 15 — 회복 40","지나간다"]},
	{"name":"피의 제단","desc":"제단이 피를 요구한다.","opts":["체력 25% — 공격 +20%","영혼 20 — 유물","거부한다"]},
	{"name":"고대 비석","desc":"읽을 수 없는 글자가 빛난다.","opts":["만진다","기록한다 (도감)","떠난다"]},
	{"name":"횃불 퍼즐","desc":"세 횃불 중 하나만 진짜다.","opts":["왼쪽 횃불","가운데 횃불","오른쪽 횃불"]},
	{"name":"버프 샘","desc":"맑은 샘이 넘친다.","opts":["완전 회복","다음 웨이브 공격 +30%"]},
	{"name":"비밀 포탈","desc":"균열 너머로 황금빛이 새어 나온다.","opts":["들어간다","지나친다"]},
	{"name":"저주받은 상자","desc":"상자가 스스로 떨린다.","opts":["연다","부순다 (광석 +25)"]},
	{"name":"떠도는 대장장이","desc":"망치를 빌려주겠다 한다.","opts":["광석 20 — 등급 +1","광석 10 — 다시 돌리기 +2","거절한다"]},
	{"name":"운명의 룰렛","desc":"바퀴가 천천히 돈다.","opts":["돌린다","떠난다"]},
	{"name":"갇힌 요정","desc":"요정이 병 안에서 두드린다.","opts":["풀어준다 (게이지 충전)","광석 +35 받는다"]},
]
const THEMES := [
	{"id":"lava","name":"용암 층","modulate":Color(1.0,0.92,0.88),"glow":Color(1.0,0.45,0.15)},
	{"id":"ice","name":"얼음 층","modulate":Color(0.88,0.95,1.05),"glow":Color(0.5,0.85,1.0)},
	{"id":"storm","name":"폭풍 층","modulate":Color(0.95,0.9,1.08),"glow":Color(0.75,0.6,1.0)},
]
const JOBS2A := ["대검전사 공격 +25%","쌍검난무 공속 +30%","원소술사 투사체 +1, 약점 강화","강령술사 소환수 +2"]
const JOBS2B := ["검신 전 능력 +15%","심연 사신 흡혈·치명 강화","운명 지배자 게이지 x1.6","불멸자 방어·재생 강화"]

static func weapon_name(shape:int, elem:int) -> String:
	return "%s %s" % [ELEMS[elem].name, SHAPES[shape].name]

static func weapon_dps(atk:float, shape:int, elem:int, fate:int, grade:int, synth:int, awakened:bool) -> float:
	var v: float = atk * SHAPES[shape].dmg * GRADES[grade].mult * FATES[fate].mult
	v *= (1.0 + synth * 0.35)
	if awakened: v *= 1.6
	return v
