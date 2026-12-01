import math
from abc import ABC, abstractmethod
from dataclasses import dataclass
from typing import List, Tuple
import httpx


@dataclass
class RouteResult:
    distance_km: float
    duration_min: float
    polyline: List[List[float]]
    provider: str


def haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    """Iki enlem boylam noktasi arasindaki kus ucusu mesafeyi kilometre olarak hesaplar."""
    earth_radius_km = 6371.0
    d_lat = math.radians(lat2 - lat1)
    d_lng = math.radians(lng2 - lng1)
    a = (
        math.sin(d_lat / 2.0) ** 2
        + math.cos(math.radians(lat1))
        * math.cos(math.radians(lat2))
        * math.sin(d_lng / 2.0) ** 2
    )
    c = 2.0 * math.atan2(math.sqrt(a), math.sqrt(1.0 - a))
    return earth_radius_km * c


class RouteProvider(ABC):
    """Harita ve rota saglayicilarini soyutlayan temel arayuz.
    Ucretsiz OSRM yerine ucretli Google veya Mapbox API gecisi yapilirsa
    sadece yeni bir alt sinif eklenerek tum sistem tek yerden degistirilebilir.
    """

    @abstractmethod
    async def get_route(self, waypoints: List[Tuple[float, float]]) -> RouteResult:
        raise NotImplementedError


class OsrmRouteProvider(RouteProvider):
    """OpenStreetMap tabanli ucretsiz OSRM rota servisi.
    Ag hatasi veya zaman asimi olursa sistemin durmamasi icin
    Haversine tabanli yol carpanli yedek hesaplamaya duser.
    """

    OSRM_BASE_URL = "https://router.project-osrm.org/route/v1/driving"
    ROAD_FACTOR = 1.28
    AVG_CITY_SPEED_KMH = 32.0

    async def get_route(self, waypoints: List[Tuple[float, float]]) -> RouteResult:
        if len(waypoints) < 2:
            return RouteResult(0.0, 0.0, [[w[0], w[1]] for w in waypoints], "fallback")

        coord_str = ";".join(f"{lng:.6f},{lat:.6f}" for lat, lng in waypoints)
        url = f"{self.OSRM_BASE_URL}/{coord_str}"
        params = {"overview": "full", "geometries": "geojson"}

        try:
            async with httpx.AsyncClient(timeout=4.5) as client:
                response = await client.get(url, params=params)
                response.raise_for_status()
                payload = response.json()

            if payload.get("code") == "Ok" and payload.get("routes"):
                route = payload["routes"][0]
                distance_km = round(route["distance"] / 1000.0, 2)
                duration_min = round(route["duration"] / 60.0, 1)
                coords = route["geometry"]["coordinates"]
                # GeoJSON [lng, lat] sirasini Flutter flutter_map icin [lat, lng] sirasina cevirir
                polyline = [[round(pt[1], 6), round(pt[0], 6)] for pt in coords]
                return RouteResult(distance_km, duration_min, polyline, "osrm")
        except Exception:
            pass

        return self._fallback_route(waypoints)

    def _fallback_route(self, waypoints: List[Tuple[float, float]]) -> RouteResult:
        total_km = 0.0
        for idx in range(len(waypoints) - 1):
            lat1, lng1 = waypoints[idx]
            lat2, lng2 = waypoints[idx + 1]
            total_km += haversine_km(lat1, lng1, lat2, lng2) * self.ROAD_FACTOR

        duration_min = (total_km / self.AVG_CITY_SPEED_KMH) * 60.0
        polyline = [[round(lat, 6), round(lng, 6)] for lat, lng in waypoints]
        return RouteResult(
            distance_km=round(total_km, 2),
            duration_min=round(duration_min, 1),
            polyline=polyline,
            provider="fallback_haversine",
        )
