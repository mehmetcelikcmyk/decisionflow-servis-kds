from typing import Dict, List, Tuple
import numpy as np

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
            if haversine_km(mid_lat, mid_lng, blk.lat, blk.lng) < 0.65:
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
    mapping = {
        "bayilma": (hospital.pediatric_er_score + hospital.allergy_score) / 2.0,
        "travma": hospital.trauma_score,
        "alerji": hospital.allergy_score,
        "yuksek_ates": hospital.fever_score,
    }
    return mapping.get(emergency_type, hospital.pediatric_er_score)


def _build_reason_text(
    item_eta: float,
    min_eta: float,
    occupancy: float,
    pediatric_er: float,
    is_top: bool,
) -> str:
    if is_top:
        if item_eta <= min_eta + 1.5 and occupancy <= 55:
            return "Varış süresi kısa ve acil yoğunluğu düşük olduğu için birinci sırada önerildi."
        if item_eta > min_eta + 1.5:
            diff = round(item_eta - min_eta, 1)
            return f"En yakın hastaneden {diff} dakika daha uzak ancak yoğunluğu daha düşük ve çocuk acil puanı yüksek."
        return "Varış süresi, çocuk acil uygunluğu ve yoğunluk dengesi en yüksek seçenek."
    if occupancy >= 75:
        return "Acil servis yoğunluğu yüksek olduğu için alternatif sırada tutuldu."
    if pediatric_er >= 9:
        return "Çocuk acil donanımı güçlü ancak toplam varış ve yoğunluk puanı geride kaldı."
    return "Alternatif hastane olarak değerlendirildi."


async def rank_hospitals_topsis(
    bus_location: Coordinate,
    hospitals: List[Hospital],
    emergency_type: str,
    weights: EmergencyWeights,
    route_provider: RouteProvider,
) -> List[HospitalRankingItem]:
    """TOPSIS cok kriterli karar verme algoritmasi ile hastaneleri puanlar.
    Kriter 0 Varis Suresi dk (maliyet)
    Kriter 1 Acil Yogunlugu yuzde (maliyet)
    Kriter 2 Cocuk Acil Uygunlugu 0-10 (fayda)
    Kriter 3 Vaka Uyumu 0-10 (fayda)
    """
    route_infos: List[Tuple[Hospital, float, float, List[List[float]]]] = []
    for hosp in hospitals:
        res = await route_provider.get_route(
            [(bus_location.lat, bus_location.lng), (hosp.lat, hosp.lng)]
        )
        route_infos.append((hosp, res.distance_km, max(res.duration_min, 1.0), res.polyline))

    matrix = np.array(
        [
            [
                eta,
                max(hosp.occupancy_percent, 1.0),
                hosp.pediatric_er_score,
                _get_case_match_score(hosp, emergency_type),
            ]
            for hosp, _, eta, _ in route_infos
        ],
        dtype=float,
    )

    # Vektor normalizasyonu
    norms = np.linalg.norm(matrix, axis=0)
    norms = np.where(norms == 0, 1.0, norms)
    normalized = matrix / norms

    raw_w = np.array(
        [weights.duration, weights.occupancy, weights.pediatric_er, weights.case_match],
        dtype=float,
    )
    w_sum = raw_w.sum()
    w = raw_w / w_sum if w_sum > 0 else np.array([0.40, 0.25, 0.20, 0.15])

    weighted = normalized * w

    # Ideal pozitif ve ideal negatif cozumler (ilk 2 kriter maliyet, son 2 kriter fayda)
    is_benefit = [False, False, True, True]
    ideal_best = np.array(
        [weighted[:, j].max() if is_benefit[j] else weighted[:, j].min() for j in range(4)]
    )
    ideal_worst = np.array(
        [weighted[:, j].min() if is_benefit[j] else weighted[:, j].max() for j in range(4)]
    )

    dist_best = np.linalg.norm(weighted - ideal_best, axis=1)
    dist_worst = np.linalg.norm(weighted - ideal_worst, axis=1)
    denom = dist_best + dist_worst
    scores = np.where(denom == 0, 0.5, dist_worst / denom)

    min_eta = min(eta for _, _, eta, _ in route_infos)
    order_indices = np.argsort(-scores)

    rankings: List[HospitalRankingItem] = []
    for rank_pos, idx in enumerate(order_indices):
        hosp, dist_km, eta_min, polyline = route_infos[int(idx)]
        score = round(float(scores[int(idx)]), 3)
        rankings.append(
            HospitalRankingItem(
                hospital_id=hosp.id,
                name=hosp.name,
                topsis_score=score,
                distance_km=dist_km,
                eta_min=eta_min,
                occupancy_percent=hosp.occupancy_percent,
                pediatric_er_score=hosp.pediatric_er_score,
                reason=_build_reason_text(
                    eta_min,
                    min_eta,
                    hosp.occupancy_percent,
                    hosp.pediatric_er_score,
                    is_top=(rank_pos == 0),
                ),
                polyline=polyline,
            )
        )

    return rankings
