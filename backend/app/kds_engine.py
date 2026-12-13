import asyncio
import math
from typing import Dict, List, Optional, Tuple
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
from .routing_service import OsrmRouteProvider, RouteProvider, RouteResult, haversine_km

FUEL_LITERS_PER_KM = 0.12

DEFAULT_CASE_WEIGHTS: Dict[str, EmergencyWeights] = {
    "bayilma": EmergencyWeights(
        duration=0.40, occupancy=0.25, pediatric_er=0.20, case_match=0.15
    ),
    "travma": EmergencyWeights(
        duration=0.35, occupancy=0.15, pediatric_er=0.20, case_match=0.30
    ),
    "alerji": EmergencyWeights(
        duration=0.45, occupancy=0.20, pediatric_er=0.20, case_match=0.15
    ),
    "yuksek_ates": EmergencyWeights(
        duration=0.30, occupancy=0.30, pediatric_er=0.25, case_match=0.15
    ),
}

BOARDING_DWELL_MIN = 0.7


def estimate_fuel_liters(distance_km: float) -> float:
    return round(distance_km * FUEL_LITERS_PER_KM, 2)


def compute_stop_etas(
    waypoints: List[Tuple[float, float]],
    leg_durations_min: List[float],
    leg_distances_km: List[float],
    ordered_students: List[Student],
    duration_scale: float = 1.0,
) -> Tuple[Dict[int, float], Dict[int, float]]:
    """Her ogrenci duragi icin servisin o duraga varis suresini ve mesafesini hesaplar."""
    if (
        len(leg_durations_min) != len(waypoints) - 1
        or len(leg_distances_km) != len(waypoints) - 1
    ):
        return {}, {}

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


def _segment_to_point_distance_km(
    lat1: float, lng1: float, lat2: float, lng2: float, plat: float, plng: float
) -> float:
    mean_lat = math.radians((lat1 + lat2) / 2.0)
    lng_scale = 111.32 * max(abs(math.cos(mean_lat)), 0.01)
    ax, ay = lng1 * lng_scale, lat1 * 111.32
    bx, by = lng2 * lng_scale, lat2 * 111.32
    px, py = plng * lng_scale, plat * 111.32
    dx, dy = bx - ax, by - ay
    len_sq = dx * dx + dy * dy
    if len_sq < 1e-9:
        return math.hypot(px - ax, py - ay)
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / len_sq))
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


def build_route_waypoints(
    start: Coordinate,
    ordered_students: List[Student],
    school: School,
    blocked_points: List[BlockedPoint],
    side_override: Optional[float] = None,
    offset_km: float = 0.55,
) -> List[Tuple[float, float]]:
    """Kapali yollarin cevresinden gecmek icin ara sapma noktalari olusturur."""
    base_points = (
        [(start.lat, start.lng)]
        + [(student.lat, student.lng) for student in ordered_students]
        + [(school.lat, school.lng)]
    )

    closed_points = [
        point for point in blocked_points if point.type == "road_closed"
    ]

    detours: Dict[int, List[Tuple[float, float]]] = {}

    for blocked in closed_points:
        best_segment = None

        for index in range(len(base_points) - 1):
            lat1, lng1 = base_points[index]
            lat2, lng2 = base_points[index + 1]

            mean_lat = math.radians((lat1 + lat2) / 2.0)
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
                    distance,
                    index,
                    t,
                    dx,
                    dy,
                    projection_x,
                    projection_y,
                    lng_scale,
                )

        if best_segment is None or best_segment[0] > 0.75:
            continue

        distance, index, t, dx, dy, proj_x, proj_y, lng_scale = best_segment
        length = math.hypot(dx, dy)
        if length < 1e-6:
            continue

        px = blocked.lng * lng_scale
        py = blocked.lat * 111.32

        cross = dx * (py - (base_points[index][0] * 111.32))
        cross -= dy * (px - (base_points[index][1] * lng_scale))

        side = (
            side_override
            if side_override is not None
            else (-1.0 if cross > 0 else 1.0)
        )
        along = min(0.25, length * 0.15)
        perpendicular_x = -dy / length
        perpendicular_y = dx / length

        points = []
        for direction in (-1.0, 1.0):
            x = proj_x + (dx / length) * along * direction
            x += perpendicular_x * offset_km * side
            y = proj_y + (dy / length) * along * direction
            y += perpendicular_y * offset_km * side
            points.append((round(y / 111.32, 6), round(x / lng_scale, 6)))

        detours.setdefault(index, []).extend(points)

    waypoints: List[Tuple[float, float]] = []
    for index, point in enumerate(base_points[:-1]):
        waypoints.append(point)
        waypoints.extend(detours.get(index, []))
    waypoints.append(base_points[-1])
    return waypoints


async def compute_best_route_with_detours(
    start: Coordinate,
    ordered_students: List[Student],
    school: School,
    blocked_points: List[BlockedPoint],
    route_provider: RouteProvider,
) -> Tuple[List[Tuple[float, float]], RouteResult]:
    """Gercek OSRM saglayicida kapali yolun her iki yanindaki aday sapmalari dener
    ve kapali noktaya en uzak kalip en kisa sure veren cadde rotasini secer.
    """
    primary_wp = build_route_waypoints(start, ordered_students, school, blocked_points)
    closed_points = [b for b in blocked_points if b.type == "road_closed"]

    if not closed_points or not isinstance(route_provider, OsrmRouteProvider):
        res = await route_provider.get_route(primary_wp)
        return primary_wp, res

    candidates = [
        primary_wp,
        build_route_waypoints(
            start, ordered_students, school, blocked_points, side_override=1.0, offset_km=0.52
        ),
        build_route_waypoints(
            start, ordered_students, school, blocked_points, side_override=-1.0, offset_km=0.52
        ),
    ]
    # Tekrarli adaylari ele
    unique_candidates: List[List[Tuple[float, float]]] = []
    for c in candidates:
        if c not in unique_candidates:
            unique_candidates.append(c)

    results = await asyncio.gather(
        *(route_provider.get_route(wp) for wp in unique_candidates)
    )

    def candidate_score(res: RouteResult) -> float:
        penalty = 0.0
        for pt in res.polyline:
            for blk in closed_points:
                d = haversine_km(pt[0], pt[1], blk.lat, blk.lng)
                if d < 0.14:
                    penalty += 25.0
                elif d < 0.25:
                    penalty += 4.0
        return res.duration_min + penalty

    best_idx = min(range(len(results)), key=lambda idx: candidate_score(results[idx]))
    return unique_candidates[best_idx], results[best_idx]


def _solve_open_tsp_matrix(
    n_students: int, cost_matrix: List[List[float]]
) -> List[int]:
    """Asimetrik sure veya maliyet matrisi uzerinde acik uclu servis rotasi cozer.
    Dugum 0 servis baslangici, 1..N ogrenci duraklari, N+1 okul hedefidir.
    Cok baslangicli En Yakin Komsu + Asimetrik 2-Opt + Asimetrik Or-Opt uygular.
    """
    if n_students == 0:
        return []
    if n_students == 1:
        return [0]

    school_node = n_students + 1

    def path_cost(order: List[int]) -> float:
        total = cost_matrix[0][order[0] + 1]
        for k in range(len(order) - 1):
            total += cost_matrix[order[k] + 1][order[k + 1] + 1]
        total += cost_matrix[order[-1] + 1][school_node]
        return total

    def greedy_from(first_idx: Optional[int] = None) -> List[int]:
        remaining = list(range(n_students))
        seq: List[int] = []
        cur_node = 0
        if first_idx is not None and first_idx in remaining:
            seq.append(first_idx)
            remaining.remove(first_idx)
            cur_node = first_idx + 1
        while remaining:
            nxt = min(remaining, key=lambda s_idx: cost_matrix[cur_node][s_idx + 1])
            seq.append(nxt)
            remaining.remove(nxt)
            cur_node = nxt + 1
        return seq

    # 1. Cok baslangicli En Yakin Komsu (varsayilan + en yakin 4 ilk durak adayi)
    nearest_starts = sorted(
        range(n_students), key=lambda s_idx: cost_matrix[0][s_idx + 1]
    )[: min(4, n_students)]
    candidates = [greedy_from(None)] + [greedy_from(s) for s in nearest_starts]
    best_order = min(candidates, key=path_cost)
    best_cost = path_cost(best_order)

    # 2. Asimetrik 2-Opt + Asimetrik Or-Opt (1, 2 ve 3 duraklik zincir tasima)
    improved = True
    max_passes = 25
    passes = 0
    while improved and passes < max_passes:
        improved = False
        passes += 1

        # 2-Opt alt dizi ters cevirme
        for i in range(n_students - 1):
            for j in range(i + 1, n_students):
                cand = best_order[:i] + best_order[i : j + 1][::-1] + best_order[j + 1 :]
                c_cost = path_cost(cand)
                if c_cost + 1e-7 < best_cost:
                    best_order = cand
                    best_cost = c_cost
                    improved = True

        # Asimetrik Or-Opt (tek yonlu caddelerde yon bozmadan durak blogu tasima)
        for chain_len in (1, 2, 3):
            if n_students <= chain_len:
                continue
            i = 0
            while i <= n_students - chain_len:
                chain = best_order[i : i + chain_len]
                rest = best_order[:i] + best_order[i + chain_len :]
                moved = False
                for pos in range(len(rest) + 1):
                    if pos == i:
                        continue
                    cand = rest[:pos] + chain + rest[pos:]
                    c_cost = path_cost(cand)
                    if c_cost + 1e-7 < best_cost:
                        best_order = cand
                        best_cost = c_cost
                        improved = True
                        moved = True
                        break
                if not moved:
                    i += 1

    return best_order


def _build_haversine_cost_matrix(
    points: List[Tuple[float, float]], blocked_points: List[BlockedPoint]
) -> List[List[float]]:
    size = len(points)
    matrix = [[0.0] * size for _ in range(size)]
    for i in range(size):
        lat1, lng1 = points[i]
        for j in range(size):
            if i == j:
                continue
            lat2, lng2 = points[j]
            base = haversine_km(lat1, lng1, lat2, lng2)
            penalty = 0.0
            for blk in blocked_points:
                seg_dist = _segment_to_point_distance_km(
                    lat1, lng1, lat2, lng2, blk.lat, blk.lng
                )
                if blk.type == "road_closed" and seg_dist < 0.45:
                    penalty += 3.0
                elif blk.type == "heavy_traffic" and seg_dist < 0.45:
                    penalty += 1.2
            matrix[i][j] = base + penalty
    return matrix


def order_stops_nearest_neighbor(
    start: Coordinate,
    students: List[Student],
    school: School,
    blocked_points: List[BlockedPoint],
) -> List[Student]:
    """Cevrimdisi veya senkron cagrilar icin cok baslangicli NN, 2-Opt ve Or-Opt siralamasi."""
    if len(students) <= 1:
        return list(students)

    points = (
        [(start.lat, start.lng)]
        + [(st.lat, st.lng) for st in students]
        + [(school.lat, school.lng)]
    )
    cost_matrix = _build_haversine_cost_matrix(points, blocked_points)
    order_indices = _solve_open_tsp_matrix(len(students), cost_matrix)
    return [students[idx] for idx in order_indices]


async def order_stops_optimal(
    start: Coordinate,
    students: List[Student],
    school: School,
    blocked_points: List[BlockedPoint],
    route_provider: RouteProvider,
) -> List[Student]:
    """OSRM table/v1/driving uzerinden gercek sokak surus suresi matrisini cekerek
    tek yonlu caddeleri dikkate alan asimetrik 2-Opt ve Or-Opt durak siralamasi yapar.
    """
    if len(students) <= 1:
        return list(students)

    points = (
        [(start.lat, start.lng)]
        + [(st.lat, st.lng) for st in students]
        + [(school.lat, school.lng)]
    )

    matrix_fn = getattr(route_provider, "get_duration_matrix", None)
    raw_matrix = await matrix_fn(points) if callable(matrix_fn) else None

    if raw_matrix is None or len(raw_matrix) != len(points):
        return order_stops_nearest_neighbor(start, students, school, blocked_points)

    size = len(points)
    adjusted: List[List[float]] = [list(row) for row in raw_matrix]
    if blocked_points:
        for i in range(size):
            lat1, lng1 = points[i]
            for j in range(size):
                if i == j:
                    continue
                lat2, lng2 = points[j]
                for blk in blocked_points:
                    seg_dist = _segment_to_point_distance_km(
                        lat1, lng1, lat2, lng2, blk.lat, blk.lng
                    )
                    if blk.type == "road_closed" and seg_dist < 0.45:
                        adjusted[i][j] += 6.0
                    elif blk.type == "heavy_traffic" and seg_dist < 0.45:
                        adjusted[i][j] += 2.5

    order_indices = _solve_open_tsp_matrix(len(students), adjusted)
    return [students[idx] for idx in order_indices]


def _get_case_match_score(hospital: Hospital, emergency_type: str) -> float:
    mapping = {
        "bayilma": (hospital.pediatric_er_score + hospital.allergy_score) / 2.0,
        "travma": hospital.trauma_score,
        "alerji": hospital.allergy_score,
        "yuksek_ates": hospital.fever_score,
    }
    if emergency_type not in mapping:
        raise ValueError(f"Desteklenmeyen acil durum türü: {emergency_type}")
    return mapping[emergency_type]


def _validate_weights(weights: EmergencyWeights) -> np.ndarray:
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
        raise ValueError("TOPSIS ağırlıklarının toplamı sıfırdan büyük olmalıdır.")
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
        reasons.append("diğer hastanelere kıyasla toplam kriter dengesi daha düşük")

    return (
        "Alternatif sırada değerlendirildi, "
        + ", ".join(reasons)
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
    if not hospitals:
        return []

    w = _validate_weights(weights)
    case_scores = [
        _get_case_match_score(hospital, emergency_type) for hospital in hospitals
    ]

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
    for hospital, result, case_score in zip(hospitals, route_results, case_scores):
        route_infos.append(
            (
                hospital,
                result.distance_km,
                max(result.duration_min, 1.0),
                result.polyline,
                case_score,
            )
        )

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

    norms = np.linalg.norm(matrix, axis=0)
    norms = np.where(norms == 0, 1.0, norms)
    normalized = matrix / norms
    weighted = normalized * w

    is_benefit = [False, False, True, True]
    ideal_best = np.array(
        [
            weighted[:, j].max() if is_benefit[j] else weighted[:, j].min()
            for j in range(4)
        ]
    )
    ideal_worst = np.array(
        [
            weighted[:, j].min() if is_benefit[j] else weighted[:, j].max()
            for j in range(4)
        ]
    )

    dist_best = np.linalg.norm(weighted - ideal_best, axis=1)
    dist_worst = np.linalg.norm(weighted - ideal_worst, axis=1)
    denominator = dist_best + dist_worst

    scores = np.divide(
        dist_worst,
        denominator,
        out=np.full_like(dist_worst, 0.5),
        where=denominator != 0,
    )

    min_eta = min(info[2] for info in route_infos)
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
