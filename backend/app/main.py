import json
from datetime import datetime
from pathlib import Path
from typing import List

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware

from .kds_engine import (
    DEFAULT_CASE_WEIGHTS,
    estimate_fuel_liters,
    order_stops_nearest_neighbor,
    rank_hospitals_topsis,
)
from .models import (
    EmergencyHospitalRequest,
    EmergencyHospitalResponse,
    Hospital,
    NotificationCreateRequest,
    NotificationItem,
    OptimizeRouteRequest,
    OptimizeRouteResponse,
    ScenarioDelta,
    ScenarioMetrics,
    School,
    Student,
    WhatIfRequest,
    WhatIfResponse,
)
from .routing_service import OsrmRouteProvider

DATA_PATH = Path(__file__).resolve().parents[2] / "data" / "gaziantep_seed.json"

app = FastAPI(
    title="DecisionFlow Öğrenci Servisi KDS API",
    version="1.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

route_provider = OsrmRouteProvider()


def _load_seed_data():
    if not DATA_PATH.exists():
        raise FileNotFoundError(f"Veri seti bulunamadi: {DATA_PATH}")
    with DATA_PATH.open("r", encoding="utf-8") as f:
        return json.load(f)


_seed = _load_seed_data()
SCHOOL = School(**_seed["school"])
STUDENTS: List[Student] = [Student(**s) for s in _seed["students"]]
HOSPITALS: List[Hospital] = [Hospital(**h) for h in _seed["hospitals"]]
NOTIFICATIONS: List[NotificationItem] = [
    NotificationItem(
        id=1,
        timestamp=datetime.now().strftime("%H:%M"),
        target="okul_yonetimi",
        category="rota_degisimi",
        message="Sabah servisi başlangıç rotası 12 öğrenci için oluşturuldu.",
    )
]


@app.get("/api/health")
async def health_check():
    return {"status": "ok", "city": _seed.get("city", "Gaziantep")}


@app.get("/api/students")
async def get_students():
    return {
        "school": SCHOOL.model_dump(),
        "default_bus_location": _seed["default_bus_location"],
        "students": [s.model_dump() for s in STUDENTS],
    }


@app.get("/api/hospitals")
async def get_hospitals():
    return {"hospitals": [h.model_dump() for h in HOSPITALS]}


@app.post("/api/route/optimize", response_model=OptimizeRouteResponse)
async def optimize_route(req: OptimizeRouteRequest):
    attending_set = set(req.attending_student_ids)
    active_students = [s for s in STUDENTS if s.id in attending_set]
    skipped_ids = [s.id for s in STUDENTS if s.id not in attending_set]

    if not active_students:
        raise HTTPException(status_code=400, detail="En az bir öğrenci seçili olmalıdır.")

    ordered_active = order_stops_nearest_neighbor(
        req.bus_location, active_students, SCHOOL, req.blocked_points
    )
    active_waypoints = (
        [(req.bus_location.lat, req.bus_location.lng)]
        + [(s.lat, s.lng) for s in ordered_active]
        + [(SCHOOL.lat, SCHOOL.lng)]
    )
    active_route = await route_provider.get_route(active_waypoints)

    # Tum ogrencilerin bindigi baz rota ile tasarruf kiyaslamasi
    ordered_all = order_stops_nearest_neighbor(
        req.bus_location, STUDENTS, SCHOOL, req.blocked_points
    )
    all_waypoints = (
        [(req.bus_location.lat, req.bus_location.lng)]
        + [(s.lat, s.lng) for s in ordered_all]
        + [(SCHOOL.lat, SCHOOL.lng)]
    )
    all_route = await route_provider.get_route(all_waypoints)

    saved_min = round(max(all_route.duration_min - active_route.duration_min, 0.0), 1)
    saved_km = max(all_route.distance_km - active_route.distance_km, 0.0)
    saved_fuel = estimate_fuel_liters(saved_km)

    if skipped_ids:
        summary = (
            f"{len(skipped_ids)} gelmeyen öğrenci rotadan çıkarıldı, "
            f"{saved_min} dakika ve {saved_fuel} litre yakıt tasarrufu sağlandı."
        )
    else:
        summary = f"Tüm {len(active_students)} öğrenci için en verimli güzergah oluşturuldu."

    return OptimizeRouteResponse(
        ordered_stop_ids=[s.id for s in ordered_active],
        skipped_student_ids=skipped_ids,
        total_distance_km=active_route.distance_km,
        total_duration_min=active_route.duration_min,
        saved_duration_min=saved_min,
        saved_fuel_liters=saved_fuel,
        provider=active_route.provider,
        polyline=active_route.polyline,
        summary_text=summary,
    )


@app.post("/api/emergency/hospital", response_model=EmergencyHospitalResponse)
async def select_emergency_hospital(req: EmergencyHospitalRequest):
    weights = req.weights or DEFAULT_CASE_WEIGHTS[req.emergency_type]
    rankings = await rank_hospitals_topsis(
        bus_location=req.bus_location,
        hospitals=HOSPITALS,
        emergency_type=req.emergency_type,
        weights=weights,
        route_provider=route_provider,
    )
    top = rankings[0]
    NOTIFICATIONS.insert(
        0,
        NotificationItem(
            id=len(NOTIFICATIONS) + 1,
            timestamp=datetime.now().strftime("%H:%M"),
            target="hepsi",
            category="acil_durum",
            message=(
                f"Acil durum bildirimi ({req.emergency_type}) servis "
                f"{top.name} yönüne çevrildi, tahmini varış {top.eta_min} dakika."
            ),
        ),
    )
    return EmergencyHospitalResponse(
        recommended_hospital_id=top.hospital_id,
        rankings=rankings,
    )


@app.post("/api/route/what-if", response_model=WhatIfResponse)
async def run_what_if_scenario(req: WhatIfRequest):
    attending_set = set(req.attending_student_ids)
    active_students = [s for s in STUDENTS if s.id in attending_set]
    if not active_students:
        raise HTTPException(status_code=400, detail="Senaryo için en az bir öğrenci seçilmelidir.")

    base_ordered = order_stops_nearest_neighbor(req.bus_location, active_students, SCHOOL, [])
    base_waypoints = (
        [(req.bus_location.lat, req.bus_location.lng)]
        + [(s.lat, s.lng) for s in base_ordered]
        + [(SCHOOL.lat, SCHOOL.lng)]
    )
    base_res = await route_provider.get_route(base_waypoints)

    scen_ordered = order_stops_nearest_neighbor(
        req.bus_location, active_students, SCHOOL, req.blocked_points
    )
    scen_waypoints = (
        [(req.bus_location.lat, req.bus_location.lng)]
        + [(s.lat, s.lng) for s in scen_ordered]
        + [(SCHOOL.lat, SCHOOL.lng)]
    )
    scen_res = await route_provider.get_route(scen_waypoints)

    # Engel sayisi ve trafik carpani ile senaryo sure ve mesafe etkisi
    block_extra_km = round(len(req.blocked_points) * 1.15, 2)
    scen_dist = round(scen_res.distance_km + block_extra_km, 2)
    scen_dur = round((scen_res.duration_min * req.traffic_multiplier) + len(req.blocked_points) * 3.5, 1)

    baseline_metrics = ScenarioMetrics(
        distance_km=base_res.distance_km,
        duration_min=base_res.duration_min,
        estimated_fuel_liters=estimate_fuel_liters(base_res.distance_km),
    )
    scenario_metrics = ScenarioMetrics(
        distance_km=scen_dist,
        duration_min=scen_dur,
        estimated_fuel_liters=estimate_fuel_liters(scen_dist),
    )
    delta = ScenarioDelta(
        distance_diff_km=round(scenario_metrics.distance_km - baseline_metrics.distance_km, 2),
        duration_diff_min=round(scenario_metrics.duration_min - baseline_metrics.duration_min, 1),
        fuel_diff_liters=round(
            scenario_metrics.estimated_fuel_liters - baseline_metrics.estimated_fuel_liters, 2
        ),
    )

    if delta.duration_diff_min > 5.0:
        rec = (
            f"Gecikme {delta.duration_diff_min} dakika artıyor, "
            "alternatif yan yol güzergahına geçilmesi ve velilere bildirim atılması önerilir."
        )
    else:
        rec = "Gecikme kritik eşik altında, mevcut optimize rota korunabilir."

    return WhatIfResponse(
        baseline=baseline_metrics,
        scenario=scenario_metrics,
        delta=delta,
        recommendation=rec,
    )


@app.get("/api/notifications", response_model=List[NotificationItem])
async def list_notifications():
    return NOTIFICATIONS


@app.post("/api/notifications", response_model=NotificationItem)
async def create_notification(req: NotificationCreateRequest):
    item = NotificationItem(
        id=len(NOTIFICATIONS) + 1,
        timestamp=datetime.now().strftime("%H:%M"),
        target=req.target,
        category=req.category,
        message=req.message,
    )
    NOTIFICATIONS.insert(0, item)
    return item
