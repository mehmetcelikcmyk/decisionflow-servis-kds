from typing import Dict, List, Tuple
import numpy as np
import asyncio
import math

from .models import (
    BlockedPoint,
    Coordinate,
    EmergencyWeights,
    Hospital,
    HospitalRankingItem,
    School,
    Student,
)
from .routing_service import RouteProvider, haversine_km

# Servis araci ortalama yakit tuketimi litre / km (sehir ici minibus ~ 12 L / 100 km)
FUEL_LITERS_PER_KM = 0.12

# Vaka turune gore varsayilan TOPSIS agirliklari
DEFAULT_CASE_WEIGHTS: Dict[str, EmergencyWeights] = {
    "bayilma": EmergencyWeights(duration=0.40, occupancy=0.25, pediatric_er=0.20, case_match=0.15),
    "travma": EmergencyWeights(duration=0.35, occupancy=0.15, pediatric_er=0.20, case_match=0.30),
    "alerji": EmergencyWeights(duration=0.45, occupancy=0.20, pediatric_er=0.20, case_match=0.15),
    "yuksek_ates": EmergencyWeights(duration=0.30, occupancy=0.30, pediatric_er=0.25, case_match=0.15),
}


def estimate_fuel_liters(distance_km: float) -> float:
    return round(distance_km * FUEL_LITERS_PER_KM, 2)

BOARDING_DWELL_MIN = 0.7


def compute_stop_etas(
    waypoints: List[Tuple[float, float]],
    leg_durations_min: List[float],
    leg_distances_km: List[float],
    ordered_students: List[Student],
    duration_scale: float = 1.0,
) -> Tuple[Dict[int, float], Dict[int, float]]:
    """Her ogrenci duragi icin servisin o duraga varis suresini ve mesafesini hesaplar.

    Bacak sureleri sirayla toplanir. Daha once binen her ogrenci icin durakta
    bekleme suresi eklenir, boylece veliye giden tahmin gercege yakin olur.
    Toplam rota suresine bekleme eklenmez, o deger sadece surus suresidir.
    Bacak sayisi ara nokta sayisiyla uyusmazsa bos sonuc doner.
    """
    if len(leg_durations_min) != len(waypoints) - 1 or len(leg_distances_km) != len(waypoints) - 1:
        return {}, {}

    # Ayni koordinatta birden fazla ogrenci varsa sirayla eslestirilir.
    ids_by_coord: Dict[Tuple[float, float], List[int]] = {}
    for student in ordered_students:
        key = (round(student.lat, 6), round(student.lng, 6))
        ids_by_coord.setdefault(key, []).append(student.id)

    eta: Dict[int, float] = {}
    dist: Dict[int, float] = {}
    cumulative_min = 0.0
    cumulative_km = 0.0
    served = 0

    for index in range(1, len(waypoints)):
        cumulative_min += leg_durations_min[index - 1] * duration_scale
        cumulative_km += leg_distances_km[index - 1]
        key = (round(waypoints[index][0], 6), round(waypoints[index][1], 6))
        pending_ids = ids_by_coord.get(key)
        if pending_ids:
            student_id = pending_ids.pop(0)
            eta[student_id] = round(cumulative_min + served * BOARDING_DWELL_MIN, 1)
            dist[student_id] = round(cumulative_km, 2)
            served += 1

    return eta, dist


def build_route_waypoints(
    start: Coordinate,
    ordered_students: List[Student],
    school: School,
    blocked_points: List[BlockedPoint],
) -> List[Tuple[float, float]]:
    """Kapalı yolların çevresinden geçmek için ara sapma noktaları oluşturur."""
    base_points = (
        [(start.lat, start.lng)]
        + [(student.lat, student.lng) for student in ordered_students]
        + [(school.lat, school.lng)]
    )

    closed_points = [
        point for point in blocked_points
        if point.type == "road_closed"
    ]

    detours = {}

    for blocked in closed_points:
        best_segment = None

        for index in range(len(base_points) - 1):
            lat1, lng1 = base_points[index]
            lat2, lng2 = base_points[index + 1]

            mean_lat = math.radians((lat1 + lat2) / 2)
            lng_scale = 111.32 * max(abs(math.cos(mean_lat)), 0.01)

            ax, ay = lng1 * lng_scale, lat1 * 111.32
            bx, by = lng2 * lng_scale, lat2 * 111.32
            px, py = blocked.lng * lng_scale, blocked.lat * 111.32

            dx, dy = bx - ax, by - ay
            length_squared = dx * dx + dy * dy

            if length_squared < 1e-9:
                continue

            t = max(
                0.0,
                min(1.0, ((px - ax) * dx + (py - ay) * dy) / length_squared),
            )

            projection_x = ax + t * dx
            projection_y = ay + t * dy
            distance = math.hypot(px - projection_x, py - projection_y)

            if best_segment is None or distance < best_segment[0]:
                best_segment = (
                    distance, index, t, dx, dy,
                    projection_x, projection_y, lng_scale,
                )

        if best_segment is None or best_segment[0] > 0.75:
            continue

        distance, index, t, dx, dy, proj_x, proj_y, lng_scale = best_segment
        length = math.hypot(dx, dy)

        if length < 1e-6:
            continue

        # Engelin koordinatlarını seçilen rota parçasının ölçeğine göre yeniden hesapla.
        px = blocked.lng * lng_scale
        py = blocked.lat * 111.32

        cross = dx * (py - (base_points[index][0] * 111.32))
        cross -= dy * (px - (base_points[index][1] * lng_scale))

        side = -1.0 if cross > 0 else 1.0

        offset = 0.55
        along = min(0.25, length * 0.15)

        perpendicular_x = -dy / length
        perpendicular_y = dx / length

        points = []
        for direction in (-1.0, 1.0):
            x = proj_x + (dx / length) * along * direction
            x += perpendicular_x * offset * side

            y = proj_y + (dy / length) * along * direction
            y += perpendicular_y * offset * side

            points.append((round(y / 111.32, 6), round(x / lng_scale, 6)))

        detours.setdefault(index, []).extend(points)

    waypoints = []

    for index, point in enumerate(base_points[:-1]):
        waypoints.append(point)
        waypoints.extend(detours.get(index, []))

    waypoints.append(base_points[-1])
    return waypoints


def order_stops_nearest_neighbor(
    start: Coordinate,
    students: List[Student],
    school: School,
    blocked_points: List[BlockedPoint],
) -> List[Student]:
    """Ogrenci duraklarini en yakin komsu ve 2-opt iyilestirmesi ile siralar.
    Yol engeline yakin gecisler icin mesafe cezasi uygular.
    """
    if len(students) <= 1:
        return list(students)

    def segment_cost(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
        base = haversine_km(lat1, lng1, lat2, lng2)
        mid_lat = (lat1 + lat2) / 2.0
        mid_lng = (lng1 + lng2) / 2.0
        penalty = 0.0
        for blk in blocked_points:
            if (
                blk.type == "road_closed"
                and haversine_km(mid_lat, mid_lng, blk.lat, blk.lng) < 0.65
            ):
                penalty += 2.5
        return base + penalty

    remaining = list(students)
    ordered: List[Student] = []
    cur_lat, cur_lng = start.lat, start.lng

    while remaining:
        next_student = min(
            remaining,
            key=lambda st: segment_cost(cur_lat, cur_lng, st.lat, st.lng),
        )
        ordered.append(next_student)
        remaining.remove(next_student)
        cur_lat, cur_lng = next_student.lat, next_student.lng

    # 2-opt yerel iyilestirme
    def total_path_cost(seq: List[Student]) -> float:
        cost = segment_cost(start.lat, start.lng, seq[0].lat, seq[0].lng)
        for i in range(len(seq) - 1):
            cost += segment_cost(seq[i].lat, seq[i].lng, seq[i + 1].lat, seq[i + 1].lng)
        cost += segment_cost(seq[-1].lat, seq[-1].lng, school.lat, school.lng)
        return cost

    improved = True
    while improved:
        improved = False
        best_cost = total_path_cost(ordered)
        for i in range(len(ordered) - 1):
            for j in range(i + 1, len(ordered)):
                candidate = ordered[:i] + ordered[i : j + 1][::-1] + ordered[j + 1 :]
                cand_cost = total_path_cost(candidate)
                if cand_cost + 1e-6 < best_cost:
                    ordered = candidate
                    best_cost = cand_cost
                    improved = True

    return ordered


def _get_case_match_score(hospital: Hospital, emergency_type: str) -> float:
    """Hastanenin acil durum türüne uygunluk puanını döndürür."""

    mapping = {
        "bayilma": (hospital.pediatric_er_score + hospital.allergy_score) / 2.0,
        "travma": hospital.trauma_score,
        "alerji": hospital.allergy_score,
        "yuksek_ates": hospital.fever_score,
    }

    if emergency_type not in mapping:
        raise ValueError(
            f"Desteklenmeyen acil durum türü: {emergency_type}"
        )

    return mapping[emergency_type]

def _validate_weights(weights: EmergencyWeights) -> np.ndarray:
    """Ağırlıkları kontrol eder ve normalize eder."""

    raw_weights = np.array(
        [
            weights.duration,
            weights.occupancy,
            weights.pediatric_er,
            weights.case_match,
        ],
        dtype=float,
    )

    if not np.all(np.isfinite(raw_weights)):
        raise ValueError("Ağırlıklar geçerli sayısal değerler olmalıdır.")

    if np.any(raw_weights < 0):
        raise ValueError("Ağırlıklar negatif olamaz.")

    total = raw_weights.sum()

    if total <= 0:
        raise ValueError(
            "TOPSIS ağırlıklarının toplamı sıfırdan büyük olmalıdır."
        )

    return raw_weights / total


def _build_reason_text(
    item_eta: float,
    min_eta: float,
    occupancy: float,
    pediatric_er: float,
    case_match: float,
    is_top: bool,
) -> str:

    details = [
        f"tahmini varış süresi {item_eta:.1f} dakika",
        f"acil servis doluluğu %{occupancy:.0f}",
        f"çocuk acil uygunluğu {pediatric_er:.1f}/10",
        f"vaka uyumu {case_match:.1f}/10",
    ]

    if is_top:
        return (
            "TOPSIS değerlendirmesinde en yüksek puanı aldı. "
            + ", ".join(details)
            + "."
        )

    reasons = []

    if item_eta > min_eta + 1.5:
        reasons.append(
            f"en hızlı seçeneğe göre {item_eta - min_eta:.1f} dakika daha uzakta"
        )

    if occupancy >= 75:
        reasons.append("acil servis doluluğu yüksek")

    if pediatric_er < 5:
        reasons.append("çocuk acil uygunluk puanı düşük")

    if case_match < 5:
        reasons.append("vaka türüne uygunluk puanı düşük")

    if not reasons:
        reasons.append(
            "diğer hastanelere kıyasla toplam kriter dengesi daha düşük"
        )

    return (
        "Alternatif sırada değerlendirildi: "
        + "; ".join(reasons)
        + ". "
        + ", ".join(details)
        + "."
    )


async def rank_hospitals_topsis(
    bus_location: Coordinate,
    hospitals: List[Hospital],
    emergency_type: str,
    weights: EmergencyWeights,
    route_provider: RouteProvider,
) -> List[HospitalRankingItem]:
    """
    TOPSIS ile hastaneleri sıralar.

    Kriterler:
    1. Varış süresi: Maliyet
    2. Acil yoğunluğu: Maliyet
    3. Çocuk acil uygunluğu: Fayda
    4. Vaka uyumu: Fayda
    """

    # Hastane yoksa boş liste döndür.
    if not hospitals:
        return []

    # Ağırlıkları doğrula ve normalize et.
    w = _validate_weights(weights)

    # Acil durum türünü ve vaka uyumlarını kontrol et.
    case_scores = [
        _get_case_match_score(hospital, emergency_type)
        for hospital in hospitals
    ]

    # Hastane rotalarını eş zamanlı hesapla.
    route_results = await asyncio.gather(
        *[
            route_provider.get_route(
                [
                    (bus_location.lat, bus_location.lng),
                    (hospital.lat, hospital.lng),
                ]
            )
            for hospital in hospitals
        ]
    )

    route_infos = []

    for hospital, result, case_score in zip(
        hospitals, route_results, case_scores
    ):
        route_infos.append(
            (
                hospital,
                result.distance_km,
                max(result.duration_min, 1.0),
                result.polyline,
                case_score,
            )
        )

    # Karar matrisi oluştur.
    matrix = np.array(
        [
            [
                eta,
                max(hospital.occupancy_percent, 1.0),
                hospital.pediatric_er_score,
                case_score,
            ]
            for hospital, _, eta, _, case_score in route_infos
        ],
        dtype=float,
    )

    # Vektör normalizasyonu.
    norms = np.linalg.norm(matrix, axis=0)
    norms = np.where(norms == 0, 1.0, norms)
    normalized = matrix / norms

    # Ağırlıklı normalize karar matrisi.
    weighted = normalized * w

    # İlk iki kriter maliyet, son iki kriter fayda kriteridir.
    is_benefit = [False, False, True, True]

    ideal_best = np.array(
        [
            weighted[:, j].max() if is_benefit[j]
            else weighted[:, j].min()
            for j in range(4)
        ]
    )

    ideal_worst = np.array(
        [
            weighted[:, j].min() if is_benefit[j]
            else weighted[:, j].max()
            for j in range(4)
        ]
    )

    # İdeal çözümlere uzaklıklar.
    dist_best = np.linalg.norm(weighted - ideal_best, axis=1)
    dist_worst = np.linalg.norm(weighted - ideal_worst, axis=1)

    denominator = dist_best + dist_worst

    scores = np.divide(
        dist_worst,
        denominator,
        out=np.full_like(dist_worst, 0.5),
        where=denominator != 0,
    )

    # En kısa varış süresi.
    min_eta = min(info[2] for info in route_infos)

    # Büyük TOPSIS puanı daha iyi sonucu gösterir.
    order_indices = np.argsort(-scores, kind="stable")

    rankings = []

    for rank_pos, idx in enumerate(order_indices):
        hospital, distance, eta, polyline, case_score = route_infos[int(idx)]

        rankings.append(
            HospitalRankingItem(
                hospital_id=hospital.id,
                name=hospital.name,
                topsis_score=round(float(scores[idx]), 3),
                distance_km=distance,
                eta_min=eta,
                occupancy_percent=hospital.occupancy_percent,
                pediatric_er_score=hospital.pediatric_er_score,
                case_match_score=case_score,
               reason=_build_reason_text(
    item_eta=eta,
    min_eta=min_eta,
    occupancy=hospital.occupancy_percent,
    pediatric_er=hospital.pediatric_er_score,
    case_match=case_score,
    is_top=(rank_pos == 0),
),
                polyline=polyline,
            )
        )

    return rankings
