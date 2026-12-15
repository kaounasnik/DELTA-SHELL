#!/usr/bin/env python3
"""
Reticle Shell — Zero-Key Flight Tracker Engine (Pure Python 3 stdlib)

CLI Modes:
  1. flight_tracker.py lookup <FLIGHT_NO> [STATE_JSON_PATH]
     Resolves flight metadata, route, great-circle coordinates, aircraft photo,
     technical specs, and live ADS-B telemetry.
  2. flight_tracker.py refresh <STATE_JSON_PATH>
     Updates live status, progress, coordinates, and ADS-B telemetry for active
     saved flights (caching aircraft photos so they are not re-fetched).
"""

import datetime
import json
import math
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

REQUEST_TIMEOUT = 8
USER_AGENT = (
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
)

# =============================================================================
# BUILT-IN IATA -> (ICAO, AIRLINE NAME) TABLE
# =============================================================================
AIRLINES_IATA = {
    "A3": ("AEE", "Aegean Airlines"),
    "OA": ("OAL", "Olympic Air"),
    "GQ": ("SEH", "SKY express"),
    "FR": ("RYR", "Ryanair"),
    "LH": ("DLH", "Lufthansa"),
    "BA": ("BAW", "British Airways"),
    "AF": ("AFR", "Air France"),
    "KL": ("KLM", "KLM"),
    "EK": ("UAE", "Emirates"),
    "TK": ("THY", "Turkish Airlines"),
    "QR": ("QTR", "Qatar Airways"),
    "U2": ("EZY", "easyJet"),
    "EC": ("EJU", "easyJet Europe"),
    "W6": ("WZZ", "Wizz Air"),
    "W4": ("WMT", "Wizz Air Malta"),
    "LX": ("SWR", "SWISS"),
    "OS": ("AUA", "Austrian Airlines"),
    "IB": ("IBE", "Iberia"),
    "AZ": ("ITY", "ITA Airways"),
    "DL": ("DAL", "Delta Air Lines"),
    "UA": ("UAL", "United Airlines"),
    "AA": ("AAL", "American Airlines"),
    "VY": ("VLG", "Vueling"),
    "SK": ("SAS", "SAS"),
    "SN": ("BEL", "Brussels Airlines"),
    "TP": ("TAP", "TAP Air Portugal"),
    "EI": ("EIN", "Aer Lingus"),
    "LO": ("LOT", "LOT Polish Airlines"),
    "AY": ("FIN", "Finnair"),
    "EW": ("EWG", "Eurowings"),
    "HV": ("TRA", "Transavia"),
    "TO": ("TVF", "Transavia France"),
    "LS": ("EXS", "Jet2"),
    "BY": ("TOM", "TUI Airways"),
    "X3": ("TUI", "TUI fly"),
    "DE": ("CFG", "Condor"),
    "PC": ("PGT", "Pegasus Airlines"),
    "CY": ("CYP", "Cyprus Airways"),
    "RO": ("ROT", "TAROM"),
    "JU": ("ASL", "Air Serbia"),
    "FB": ("LZB", "Bulgaria Air"),
    "OU": ("CTN", "Croatia Airlines"),
    "BT": ("BTI", "airBaltic"),
    "DY": ("NOZ", "Norwegian"),
    "D8": ("NSZ", "Norwegian Sweden"),
    "FI": ("ICE", "Icelandair"),
    "UX": ("AEA", "Air Europa"),
    "V7": ("VOE", "Volotea"),
    "EY": ("ETD", "Etihad Airways"),
    "SV": ("SVA", "Saudia"),
    "MS": ("MSR", "EgyptAir"),
    "RJ": ("RJA", "Royal Jordanian"),
    "ME": ("MEA", "Middle East Airlines"),
    "LY": ("ELY", "El Al"),
    "AC": ("ACA", "Air Canada"),
    "WS": ("WJA", "WestJet"),
    "WN": ("SWA", "Southwest Airlines"),
    "B6": ("JBU", "JetBlue"),
    "AS": ("ASA", "Alaska Airlines"),
    "NK": ("NKS", "Spirit Airlines"),
    "F9": ("FFT", "Frontier Airlines"),
    "SQ": ("SIA", "Singapore Airlines"),
    "QF": ("QFA", "Qantas"),
    "CX": ("CPA", "Cathay Pacific"),
    "NH": ("ANA", "ANA"),
    "JL": ("JAL", "Japan Airlines"),
    "KE": ("KAL", "Korean Air"),
    "OZ": ("AAR", "Asiana Airlines"),
    "TG": ("THA", "Thai Airways"),
    "AI": ("AIC", "Air India"),
    "6E": ("IGO", "IndiGo"),
    "CA": ("CCA", "Air China"),
    "MU": ("CES", "China Eastern"),
    "CZ": ("CSN", "China Southern"),
    "BR": ("EVA", "EVA Air"),
    "CI": ("CAL", "China Airlines"),
    "NZ": ("ANZ", "Air New Zealand"),
    "LA": ("LAN", "LATAM"),
    "AM": ("AMX", "Aeromexico"),
    "AV": ("AVA", "Avianca"),
    "ET": ("ETH", "Ethiopian Airlines"),
    "SA": ("SAA", "South African Airways"),
    "AT": ("RAM", "Royal Air Maroc"),
}

AIRLINES_ICAO = {
    icao: (iata, name) for iata, (icao, name) in AIRLINES_IATA.items()
}

# =============================================================================
# BUILT-IN AIRPORT COORDINATES & ICAO -> IATA LOOKUP TABLE (165+ AIRPORTS)
# Format: IATA -> (ICAO, City, Lat, Lon)
# =============================================================================
AIRPORTS_IATA = {
    # Greece & Cyprus
    "ATH": ("LGAV", "Athens", 37.9364, 23.9445),
    "SKG": ("LGTS", "Thessaloniki", 40.5197, 22.9709),
    "HER": ("LGIR", "Heraklion", 35.3397, 25.1803),
    "RHO": ("LGRP", "Rhodes", 36.4054, 28.0862),
    "CFU": ("LGKR", "Corfu", 39.6019, 19.9117),
    "CHQ": ("LGSA", "Chania", 35.5317, 24.1497),
    "JTR": ("LGSR", "Santorini", 36.3992, 25.4793),
    "JMK": ("LGMK", "Mykonos", 37.4351, 25.3481),
    "KGS": ("LGKO", "Kos", 36.7933, 27.0917),
    "ZTH": ("LGZA", "Zakynthos", 37.7509, 20.8843),
    "EFL": ("LGKF", "Kefalonia", 38.1201, 20.5005),
    "PVK": ("LGPZ", "Preveza", 38.9255, 20.7653),
    "MJT": ("LGMT", "Mytilene", 39.0567, 26.5983),
    "SMI": ("LGSM", "Samos", 37.6900, 26.9117),
    "JKH": ("LGHI", "Chios", 38.3432, 26.1406),
    "AXD": ("LGAL", "Alexandroupoli", 40.8559, 25.9563),
    "KVA": ("LGKV", "Kavala", 40.9133, 24.6192),
    "KLX": ("LGKL", "Kalamata", 37.0683, 22.0255),
    "IOA": ("LGIO", "Ioannina", 39.6964, 20.8225),
    "LXS": ("LGLM", "Lemnos", 39.9171, 25.2363),
    "PAS": ("LGPA", "Paros", 37.0208, 25.1131),
    "JNX": ("LGNX", "Naxos", 37.0811, 25.3681),
    "LCA": ("LCLK", "Larnaca", 34.8751, 33.6249),
    "PFO": ("LCPH", "Paphos", 34.7180, 32.4857),
    # United Kingdom & Ireland
    "LHR": ("EGLL", "London", 51.4700, -0.4543),
    "LGW": ("EGKK", "London", 51.1537, -0.1821),
    "STN": ("EGSS", "London", 51.8850, 0.2350),
    "LTN": ("EGGW", "London", 51.8747, -0.3683),
    "LCY": ("EGLC", "London", 51.5053, 0.0553),
    "MAN": ("EGCC", "Manchester", 53.3537, -2.2750),
    "EDI": ("EGPH", "Edinburgh", 55.9500, -3.3725),
    "BHX": ("EGBB", "Birmingham", 52.4539, -1.7480),
    "BRS": ("EGGD", "Bristol", 51.3827, -2.7191),
    "GLA": ("EGPF", "Glasgow", 55.8719, -4.4331),
    "NCL": ("EGNT", "Newcastle", 55.0375, -1.6917),
    "BFS": ("EGAA", "Belfast", 54.6575, -6.2158),
    "DUB": ("EIDW", "Dublin", 53.4213, -6.2701),
    "ORK": ("EICK", "Cork", 51.8413, -8.4911),
    # Western & Central Europe
    "CDG": ("LFPG", "Paris", 49.0097, 2.5479),
    "ORY": ("LFPO", "Paris", 48.7262, 2.3652),
    "NCE": ("LFMN", "Nice", 43.6584, 7.2159),
    "LYS": ("LFLL", "Lyon", 45.7256, 5.0811),
    "MRS": ("LFML", "Marseille", 43.4393, 5.2214),
    "TLS": ("LFBO", "Toulouse", 43.6291, 1.3638),
    "BOD": ("LFBD", "Bordeaux", 44.8283, -0.7156),
    "NTE": ("LFRS", "Nantes", 47.1532, -1.6107),
    "FRA": ("EDDF", "Frankfurt", 50.0379, 8.5622),
    "MUC": ("EDDM", "Munich", 48.3537, 11.7750),
    "BER": ("EDDB", "Berlin", 52.3667, 13.5033),
    "DUS": ("EDDL", "Dusseldorf", 51.2895, 6.7668),
    "HAM": ("EDDH", "Hamburg", 53.6304, 9.9882),
    "STR": ("EDDS", "Stuttgart", 48.6899, 9.2220),
    "CGN": ("EDDK", "Cologne", 50.8659, 7.1427),
    "HAJ": ("EDDV", "Hanover", 52.4611, 9.6851),
    "NUE": ("EDDN", "Nuremberg", 49.4987, 11.0669),
    "AMS": ("EHAM", "Amsterdam", 52.3105, 4.7683),
    "EIN": ("EHEH", "Eindhoven", 51.4501, 5.3745),
    "BRU": ("EBBR", "Brussels", 50.9014, 4.4844),
    "CRL": ("EBCI", "Charleroi", 50.4592, 4.4538),
    "LUX": ("ELLX", "Luxembourg", 49.6233, 6.2044),
    "ZRH": ("LSZH", "Zurich", 47.4647, 8.5492),
    "GVA": ("LSGG", "Geneva", 46.2381, 6.1090),
    "BSL": ("LFSB", "Basel", 47.5896, 7.5299),
    "VIE": ("LOWW", "Vienna", 48.1103, 16.5697),
    # Southern Europe
    "FCO": ("LIRF", "Rome", 41.8003, 12.2389),
    "CIA": ("LIRA", "Rome", 41.7994, 12.5949),
    "MXP": ("LIMC", "Milan", 45.6306, 8.7281),
    "LIN": ("LIML", "Milan", 45.4451, 9.2767),
    "BGY": ("LIME", "Bergamo", 45.6739, 9.7042),
    "VCE": ("LIPZ", "Venice", 45.5053, 12.3519),
    "NAP": ("LIRN", "Naples", 40.8860, 14.2908),
    "BLQ": ("LIPE", "Bologna", 44.5354, 11.2887),
    "CTA": ("LICC", "Catania", 37.4668, 15.0664),
    "FLR": ("LIRQ", "Florence", 43.8100, 11.2051),
    "PSA": ("LIRP", "Pisa", 43.6839, 10.3927),
    "PMO": ("LICJ", "Palermo", 38.1760, 13.0910),
    "BRI": ("LIBD", "Bari", 41.1389, 16.7606),
    "MAD": ("LEMD", "Madrid", 40.4983, -3.5676),
    "BCN": ("LEBL", "Barcelona", 41.2974, 2.0833),
    "AGP": ("LEMG", "Malaga", 36.6749, -4.4991),
    "PMI": ("LEPA", "Palma", 39.5517, 2.7388),
    "ALC": ("LEAL", "Alicante", 38.2822, -0.5582),
    "VLC": ("LEVC", "Valencia", 39.4893, -0.4816),
    "SVQ": ("LEZL", "Seville", 37.4180, -5.8931),
    "BIO": ("LEBB", "Bilbao", 43.3011, -2.9106),
    "IBZ": ("LEIB", "Ibiza", 38.8729, 1.3731),
    "TFS": ("GCTS", "Tenerife", 28.0445, -16.5725),
    "LPA": ("GCLP", "Gran Canaria", 27.9319, -15.3866),
    "LIS": ("LPPT", "Lisbon", 38.7742, -9.1342),
    "OPO": ("LPPR", "Porto", 41.2481, -8.6814),
    "FAO": ("LPFR", "Faro", 37.0144, -7.9659),
    "MLA": ("LMML", "Malta", 35.8575, 14.4775),
    # Northern & Eastern Europe
    "CPH": ("EKCH", "Copenhagen", 55.6180, 12.6508),
    "ARN": ("ESSA", "Stockholm", 59.6519, 17.9186),
    "GOT": ("ESGG", "Gothenburg", 57.6628, 12.2798),
    "OSL": ("ENGM", "Oslo", 60.1939, 11.1004),
    "BGO": ("ENBR", "Bergen", 60.2934, 5.2181),
    "HEL": ("EFHK", "Helsinki", 60.3172, 24.9633),
    "KEF": ("BIKF", "Reykjavik", 63.9850, -22.6056),
    "WAW": ("EPWA", "Warsaw", 52.1657, 20.9671),
    "KRK": ("EPKK", "Krakow", 50.0777, 19.7848),
    "GDN": ("EPGD", "Gdansk", 54.3776, 18.4662),
    "PRG": ("LKPR", "Prague", 50.1008, 14.2600),
    "BUD": ("LHBP", "Budapest", 47.4369, 19.2556),
    "OTP": ("LROP", "Bucharest", 44.5711, 26.0850),
    "SOF": ("LBSF", "Sofia", 42.6967, 23.4114),
    "BEG": ("LYBE", "Belgrade", 44.8184, 20.3091),
    "ZAG": ("LDZA", "Zagreb", 45.7429, 16.0688),
    "SPU": ("LDSP", "Split", 43.5389, 16.2980),
    "DBV": ("LDDU", "Dubrovnik", 42.5614, 18.2682),
    "LJU": ("LJLJ", "Ljubljana", 46.2237, 14.4576),
    "TIA": ("LATI", "Tirana", 41.4147, 19.7206),
    "SKP": ("LWSK", "Skopje", 41.9616, 21.6214),
    "RIX": ("EVRA", "Riga", 56.9236, 23.9711),
    "TLL": ("EETN", "Tallinn", 59.4133, 24.8328),
    "VNO": ("EYVI", "Vilnius", 54.6341, 25.2858),
    # Turkey, Middle East & North Africa
    "IST": ("LTFM", "Istanbul", 41.2753, 28.7519),
    "SAW": ("LTFJ", "Istanbul", 40.8986, 29.3092),
    "AYT": ("LTAI", "Antalya", 36.8987, 30.8005),
    "ESB": ("LTAC", "Ankara", 40.1281, 32.9951),
    "ADB": ("LTBJ", "Izmir", 38.2924, 27.1570),
    "DXB": ("OMDB", "Dubai", 25.2532, 55.3657),
    "AUH": ("OMAA", "Abu Dhabi", 24.4330, 54.6511),
    "DOH": ("OTHH", "Doha", 25.2731, 51.6081),
    "RUH": ("OERK", "Riyadh", 24.9576, 46.6988),
    "JED": ("OEJN", "Jeddah", 21.6796, 39.1565),
    "KWI": ("OKBK", "Kuwait City", 29.2266, 47.9689),
    "MCT": ("OOMS", "Muscat", 23.5933, 58.2844),
    "BAH": ("OBBI", "Bahrain", 26.2708, 50.6336),
    "TLV": ("LLBG", "Tel Aviv", 32.0114, 34.8867),
    "AMM": ("OJAI", "Amman", 31.7226, 35.9932),
    "BEY": ("OLBA", "Beirut", 33.8209, 35.4884),
    "CAI": ("HECA", "Cairo", 30.1219, 31.4056),
    "CMN": ("GMMN", "Casablanca", 33.3675, -7.5898),
    "TUN": ("DTTA", "Tunis", 36.8510, 10.2272),
    # North America
    "JFK": ("KJFK", "New York", 40.6413, -73.7781),
    "EWR": ("KEWR", "Newark", 40.6895, -74.1745),
    "LGA": ("KLGA", "New York", 40.7769, -73.8740),
    "BOS": ("KBOS", "Boston", 42.3656, -71.0096),
    "IAD": ("KIAD", "Washington", 38.9531, -77.4565),
    "DCA": ("KDCA", "Washington", 38.8512, -77.0402),
    "PHL": ("KPHL", "Philadelphia", 39.8744, -75.2424),
    "ORD": ("KORD", "Chicago", 41.9742, -87.9073),
    "ATL": ("KATL", "Atlanta", 33.6407, -84.4277),
    "MIA": ("KMIA", "Miami", 25.7959, -80.2870),
    "MCO": ("KMCO", "Orlando", 28.4294, -81.3089),
    "CLT": ("KCLT", "Charlotte", 35.2140, -80.9431),
    "DTW": ("KDTW", "Detroit", 42.2124, -83.3534),
    "MSP": ("KMSP", "Minneapolis", 44.8848, -93.2223),
    "DFW": ("KDFW", "Dallas", 32.8998, -97.0403),
    "IAH": ("KIAH", "Houston", 29.9902, -95.3368),
    "DEN": ("KDEN", "Denver", 39.8561, -104.6737),
    "PHX": ("KPHX", "Phoenix", 33.4343, -112.0116),
    "LAX": ("KLAX", "Los Angeles", 33.9416, -118.4085),
    "SFO": ("KSFO", "San Francisco", 37.6213, -122.3790),
    "SEA": ("KSEA", "Seattle", 47.4502, -122.3088),
    "LAS": ("KLAS", "Las Vegas", 36.0840, -115.1537),
    "YYZ": ("CYYZ", "Toronto", 43.6777, -79.6248),
    "YUL": ("CYUL", "Montreal", 45.4706, -73.7408),
    "YVR": ("CYVR", "Vancouver", 49.1967, -123.1815),
    "MEX": ("MMMX", "Mexico City", 19.4361, -99.0719),
    "CUN": ("MMUN", "Cancun", 21.0365, -86.8771),
    # Asia-Pacific, South America & Africa
    "HND": ("RJTT", "Tokyo", 35.5494, 139.7798),
    "NRT": ("RJAA", "Tokyo", 35.7720, 140.3929),
    "KIX": ("RJBB", "Osaka", 34.4273, 135.2440),
    "ICN": ("RKSI", "Seoul", 37.4602, 126.4407),
    "SIN": ("WSSS", "Singapore", 1.3644, 103.9915),
    "HKG": ("VHHH", "Hong Kong", 22.3080, 113.9185),
    "BKK": ("VTBS", "Bangkok", 13.6900, 100.7501),
    "KUL": ("WMKK", "Kuala Lumpur", 2.7456, 101.7072),
    "DEL": ("VIDP", "Delhi", 28.5562, 77.1000),
    "BOM": ("VABB", "Mumbai", 19.0896, 72.8656),
    "PEK": ("ZBAA", "Beijing", 40.0799, 116.6031),
    "PVG": ("ZSPD", "Shanghai", 31.1443, 121.8083),
    "TPE": ("RCTP", "Taipei", 25.0797, 121.2342),
    "SYD": ("YSSY", "Sydney", -33.9399, 151.1753),
    "MEL": ("YMML", "Melbourne", -37.6690, 144.8410),
    "BNE": ("YBBN", "Brisbane", -27.3842, 153.1175),
    "AKL": ("NZAA", "Auckland", -37.0082, 174.7850),
    "GRU": ("SBGR", "Sao Paulo", -23.4356, -46.4731),
    "EZE": ("SAEZ", "Buenos Aires", -34.8222, -58.5358),
    "BOG": ("SKBO", "Bogota", 4.7016, -74.1469),
    "JNB": ("FAOR", "Johannesburg", -26.1367, 28.2411),
    "CPT": ("FACT", "Cape Town", -33.9648, 18.6017),
    "ADD": ("HAAB", "Addis Ababa", 8.9779, 38.7993),
}

AIRPORTS_ICAO = {
    icao: (iata, city, lat, lon)
    for iata, (icao, city, lat, lon) in AIRPORTS_IATA.items()
}

# =============================================================================
# CURATED OFFLINE-SAFE ICAO AIRCRAFT TECHNICAL SPECS & WIKI FALLBACKS
# =============================================================================
AIRCRAFT_SPECS = {
    "A319": {
        "modelName": "Airbus A319",
        "manufacturer": "Airbus",
        "engines": "2× CFM56 / IAE V2500",
        "seats": 144,
        "cruiseMach": "M0.78",
        "rangeKm": 6950,
        "wingspanM": 35.8,
        "wiki": "Airbus_A319",
    },
    "A320": {
        "modelName": "Airbus A320",
        "manufacturer": "Airbus",
        "engines": "2× CFM56 / IAE V2500",
        "seats": 180,
        "cruiseMach": "M0.78",
        "rangeKm": 6100,
        "wingspanM": 35.8,
        "wiki": "Airbus_A320_family",
    },
    "A20N": {
        "modelName": "Airbus A320neo",
        "manufacturer": "Airbus",
        "engines": "2× PW1100G / LEAP-1A",
        "seats": 186,
        "cruiseMach": "M0.78",
        "rangeKm": 6300,
        "wingspanM": 35.8,
        "wiki": "Airbus_A320neo_family",
    },
    "A321": {
        "modelName": "Airbus A321",
        "manufacturer": "Airbus",
        "engines": "2× CFM56 / IAE V2500",
        "seats": 210,
        "cruiseMach": "M0.78",
        "rangeKm": 5950,
        "wingspanM": 35.8,
        "wiki": "Airbus_A321",
    },
    "A21N": {
        "modelName": "Airbus A321neo",
        "manufacturer": "Airbus",
        "engines": "2× PW1100G / LEAP-1A",
        "seats": 220,
        "cruiseMach": "M0.78",
        "rangeKm": 7400,
        "wingspanM": 35.8,
        "wiki": "Airbus_A321neo",
    },
    "A332": {
        "modelName": "Airbus A330-200",
        "manufacturer": "Airbus",
        "engines": "2× CF6 / PW4000 / Trent 700",
        "seats": 260,
        "cruiseMach": "M0.82",
        "rangeKm": 13450,
        "wingspanM": 60.3,
        "wiki": "Airbus_A330",
    },
    "A333": {
        "modelName": "Airbus A330-300",
        "manufacturer": "Airbus",
        "engines": "2× CF6 / PW4000 / Trent 700",
        "seats": 300,
        "cruiseMach": "M0.82",
        "rangeKm": 11750,
        "wingspanM": 60.3,
        "wiki": "Airbus_A330",
    },
    "A339": {
        "modelName": "Airbus A330-900neo",
        "manufacturer": "Airbus",
        "engines": "2× RR Trent 7000",
        "seats": 300,
        "cruiseMach": "M0.82",
        "rangeKm": 13334,
        "wingspanM": 64.0,
        "wiki": "Airbus_A330neo",
    },
    "A359": {
        "modelName": "Airbus A350-900",
        "manufacturer": "Airbus",
        "engines": "2× RR Trent XWB-84",
        "seats": 325,
        "cruiseMach": "M0.85",
        "rangeKm": 15372,
        "wingspanM": 64.8,
        "wiki": "Airbus_A350",
    },
    "A35K": {
        "modelName": "Airbus A350-1000",
        "manufacturer": "Airbus",
        "engines": "2× RR Trent XWB-97",
        "seats": 375,
        "cruiseMach": "M0.85",
        "rangeKm": 16100,
        "wingspanM": 64.8,
        "wiki": "Airbus_A350",
    },
    "A388": {
        "modelName": "Airbus A380-800",
        "manufacturer": "Airbus",
        "engines": "4× GP7200 / Trent 900",
        "seats": 517,
        "cruiseMach": "M0.85",
        "rangeKm": 14800,
        "wingspanM": 79.8,
        "wiki": "Airbus_A380",
    },
    "B737": {
        "modelName": "Boeing 737-700",
        "manufacturer": "Boeing",
        "engines": "2× CFM56-7B",
        "seats": 143,
        "cruiseMach": "M0.78",
        "rangeKm": 5570,
        "wingspanM": 35.8,
        "wiki": "Boeing_737_Next_Generation",
    },
    "B738": {
        "modelName": "Boeing 737-800",
        "manufacturer": "Boeing",
        "engines": "2× CFM56-7B",
        "seats": 189,
        "cruiseMach": "M0.78",
        "rangeKm": 5436,
        "wingspanM": 35.8,
        "wiki": "Boeing_737_Next_Generation",
    },
    "B38M": {
        "modelName": "Boeing 737 MAX 8",
        "manufacturer": "Boeing",
        "engines": "2× CFM LEAP-1B",
        "seats": 189,
        "cruiseMach": "M0.79",
        "rangeKm": 6570,
        "wingspanM": 35.9,
        "wiki": "Boeing_737_MAX",
    },
    "B739": {
        "modelName": "Boeing 737-900ER",
        "manufacturer": "Boeing",
        "engines": "2× CFM56-7B",
        "seats": 180,
        "cruiseMach": "M0.78",
        "rangeKm": 5460,
        "wingspanM": 35.8,
        "wiki": "Boeing_737_Next_Generation",
    },
    "B752": {
        "modelName": "Boeing 757-200",
        "manufacturer": "Boeing",
        "engines": "2× RB211 / PW2000",
        "seats": 200,
        "cruiseMach": "M0.80",
        "rangeKm": 7250,
        "wingspanM": 38.1,
        "wiki": "Boeing_757",
    },
    "B763": {
        "modelName": "Boeing 767-300ER",
        "manufacturer": "Boeing",
        "engines": "2× CF6 / PW4000",
        "seats": 240,
        "cruiseMach": "M0.80",
        "rangeKm": 11070,
        "wingspanM": 47.6,
        "wiki": "Boeing_767",
    },
    "B772": {
        "modelName": "Boeing 777-200ER",
        "manufacturer": "Boeing",
        "engines": "2× GE90 / Trent 800",
        "seats": 312,
        "cruiseMach": "M0.84",
        "rangeKm": 13080,
        "wingspanM": 60.9,
        "wiki": "Boeing_777",
    },
    "B77W": {
        "modelName": "Boeing 777-300ER",
        "manufacturer": "Boeing",
        "engines": "2× GE90-115B",
        "seats": 365,
        "cruiseMach": "M0.84",
        "rangeKm": 13650,
        "wingspanM": 64.8,
        "wiki": "Boeing_777",
    },
    "B788": {
        "modelName": "Boeing 787-8 Dreamliner",
        "manufacturer": "Boeing",
        "engines": "2× GEnx / Trent 1000",
        "seats": 248,
        "cruiseMach": "M0.85",
        "rangeKm": 13530,
        "wingspanM": 60.1,
        "wiki": "Boeing_787_Dreamliner",
    },
    "B789": {
        "modelName": "Boeing 787-9 Dreamliner",
        "manufacturer": "Boeing",
        "engines": "2× GEnx / Trent 1000",
        "seats": 296,
        "cruiseMach": "M0.85",
        "rangeKm": 14010,
        "wingspanM": 60.1,
        "wiki": "Boeing_787_Dreamliner",
    },
    "B78X": {
        "modelName": "Boeing 787-10 Dreamliner",
        "manufacturer": "Boeing",
        "engines": "2× GEnx / Trent 1000",
        "seats": 336,
        "cruiseMach": "M0.85",
        "rangeKm": 11730,
        "wingspanM": 60.1,
        "wiki": "Boeing_787_Dreamliner",
    },
    "BCS1": {
        "modelName": "Airbus A220-100",
        "manufacturer": "Airbus",
        "engines": "2× PW1500G",
        "seats": 120,
        "cruiseMach": "M0.78",
        "rangeKm": 6390,
        "wingspanM": 35.1,
        "wiki": "Airbus_A220",
    },
    "BCS3": {
        "modelName": "Airbus A220-300",
        "manufacturer": "Airbus",
        "engines": "2× PW1500G",
        "seats": 145,
        "cruiseMach": "M0.78",
        "rangeKm": 6297,
        "wingspanM": 35.1,
        "wiki": "Airbus_A220",
    },
    "E190": {
        "modelName": "Embraer E190",
        "manufacturer": "Embraer",
        "engines": "2× GE CF34-10E",
        "seats": 100,
        "cruiseMach": "M0.78",
        "rangeKm": 4537,
        "wingspanM": 28.7,
        "wiki": "Embraer_E-Jet_family",
    },
    "E195": {
        "modelName": "Embraer E195",
        "manufacturer": "Embraer",
        "engines": "2× GE CF34-10E",
        "seats": 120,
        "cruiseMach": "M0.78",
        "rangeKm": 4260,
        "wingspanM": 28.7,
        "wiki": "Embraer_E-Jet_family",
    },
    "AT76": {
        "modelName": "ATR 72-600",
        "manufacturer": "ATR",
        "engines": "2× PW127M Turboprop",
        "seats": 72,
        "cruiseMach": "M0.45",
        "rangeKm": 1370,
        "wingspanM": 27.1,
        "wiki": "ATR_72",
    },
    "DH8D": {
        "modelName": "Dash 8 Q400",
        "manufacturer": "De Havilland",
        "engines": "2× PW150A Turboprop",
        "seats": 78,
        "cruiseMach": "M0.55",
        "rangeKm": 2040,
        "wingspanM": 28.4,
        "wiki": "De_Havilland_Canada_Dash_8",
    },
    "CRJ9": {
        "modelName": "Bombardier CRJ-900",
        "manufacturer": "Bombardier",
        "engines": "2× GE CF34-8C5",
        "seats": 90,
        "cruiseMach": "M0.78",
        "rangeKm": 2876,
        "wingspanM": 24.9,
        "wiki": "Bombardier_CRJ700_series",
    },
}

# Map IATA equipment codes & variants to canonical ICAO type codes
AIRCRAFT_ALIASES = {
    "319": "A319",
    "320": "A320",
    "32S": "A320",
    "32N": "A20N",
    "321": "A321",
    "32Q": "A21N",
    "332": "A332",
    "333": "A333",
    "339": "A339",
    "359": "A359",
    "351": "A35K",
    "388": "A388",
    "737": "B737",
    "738": "B738",
    "73H": "B738",
    "739": "B739",
    "7M8": "B38M",
    "7M9": "B38M",
    "B39M": "B38M",
    "752": "B752",
    "763": "B763",
    "772": "B772",
    "77W": "B77W",
    "788": "B788",
    "789": "B789",
    "781": "B78X",
    "221": "BCS1",
    "223": "BCS3",
    "E90": "E190",
    "E95": "E195",
    "E290": "E190",
    "E295": "E195",
    "AT7": "AT76",
    "AT72": "AT76",
    "AT75": "AT76",
    "DH4": "DH8D",
    "CRJX": "CRJ9",
    "A19N": "A319",
    "A338": "A339",
}


def resolve_aircraft_info(raw_code, fallback_text=""):
    """Returns canonical (icaoCode, shortName, fullModel, specsDict, wikiPage)."""
    c = str(raw_code or "").strip().upper()
    canon = AIRCRAFT_ALIASES.get(c, c)
    spec = AIRCRAFT_SPECS.get(canon)
    if spec:
        short = spec["modelName"].replace("Airbus ", "").replace("Boeing ", "").replace("Embraer ", "").replace("Bombardier ", "")
        specs_out = {
            "modelName": spec["modelName"],
            "manufacturer": spec["manufacturer"],
            "engines": spec["engines"],
            "seats": spec["seats"],
            "cruiseMach": spec["cruiseMach"],
            "rangeKm": spec["rangeKm"],
            "wingspanM": spec["wingspanM"],
        }
        return canon, short, spec["modelName"], specs_out, spec.get("wiki", "")
    model_str = str(fallback_text or c or "").strip()
    return c, model_str, model_str, {}, ""


# =============================================================================
# GEODESIC & UTILITY HELPERS
# =============================================================================
def now_utc():
    return datetime.datetime.now(datetime.timezone.utc)


def now_ms():
    return int(time.time() * 1000)


def parse_iso(value):
    if not value:
        return None
    s = str(value).strip()
    if not s:
        return None
    try:
        if s.endswith("Z"):
            s = s[:-1] + "+00:00"
        dt = datetime.datetime.fromisoformat(s)
        if dt.tzinfo is None:
            dt = dt.astimezone()
        return dt.astimezone(datetime.timezone.utc)
    except Exception:
        return None


def unix_to_iso(ts):
    if ts is None:
        return ""
    try:
        val = float(ts)
        if val <= 0:
            return ""
        if val > 1e12:
            val /= 1000.0
        return (
            datetime.datetime.fromtimestamp(val, tz=datetime.timezone.utc)
            .replace(microsecond=0)
            .isoformat()
            .replace("+00:00", "Z")
        )
    except Exception:
        return ""


def haversine_km(lat1, lon1, lat2, lon2):
    r = 6371.0
    p1 = math.radians(lat1)
    p2 = math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2.0) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2.0) ** 2
    return 2.0 * r * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1.0 - a)))


def gc_interpolate(lat1, lon1, lat2, lon2, frac):
    """Exact spherical linear interpolation along great-circle path."""
    f = max(0.0, min(1.0, float(frac)))
    if f <= 0.0:
        return float(lat1), float(lon1)
    if f >= 1.0:
        return float(lat2), float(lon2)
    p1, l1 = math.radians(lat1), math.radians(lon1)
    p2, l2 = math.radians(lat2), math.radians(lon2)
    dp = p2 - p1
    dl = l2 - l1
    a = math.sin(dp / 2.0) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2.0) ** 2
    d = 2.0 * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1.0 - a)))
    if d < 1e-6:
        return float(lat1), float(lon1)
    sin_d = math.sin(d)
    A = math.sin((1.0 - f) * d) / sin_d
    B = math.sin(f * d) / sin_d
    x = A * math.cos(p1) * math.cos(l1) + B * math.cos(p2) * math.cos(l2)
    y = A * math.cos(p1) * math.sin(l1) + B * math.cos(p2) * math.sin(l2)
    z = A * math.sin(p1) + B * math.sin(p2)
    lat = math.degrees(math.atan2(z, math.sqrt(x * x + y * y)))
    lon = math.degrees(math.atan2(y, x))
    return lat, lon


def gc_bearing(lat1, lon1, lat2, lon2):
    """True initial compass bearing in degrees [0, 360) from point 1 to point 2."""
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dl = math.radians(lon2 - lon1)
    y = math.sin(dl) * math.cos(p2)
    x = math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl)
    if abs(x) < 1e-12 and abs(y) < 1e-12:
        return 90.0
    return (math.degrees(math.atan2(y, x)) + 360.0) % 360.0


def build_route_points(lat1, lon1, lat2, lon2, count=20):
    if lat1 is None or lon1 is None or lat2 is None or lon2 is None:
        return []
    pts = []
    steps = max(2, int(count) - 1)
    for i in range(steps + 1):
        lat, lon = gc_interpolate(lat1, lon1, lat2, lon2, i / float(steps))
        pts.append([round(lat, 4), round(lon, 4)])
    return pts


def airport_info(code):
    c = str(code or "").strip().upper()
    if not c:
        return "", "", None, None
    if c in AIRPORTS_IATA:
        _, city, lat, lon = AIRPORTS_IATA[c]
        return c, city, lat, lon
    if c in AIRPORTS_ICAO:
        iata, city, lat, lon = AIRPORTS_ICAO[c]
        return iata, city, lat, lon
    return c[:3], "", None, None


def parse_flight_code(raw_code):
    cleaned = re.sub(r"[^A-Za-z0-9]", "", str(raw_code or "").upper())
    if not cleaned:
        return {
            "compact": "",
            "display": "",
            "iataPrefix": "",
            "icaoPrefix": "",
            "number": "",
            "callsign": "",
            "altCallsigns": [],
            "airline": "",
        }

    m_icao = re.match(r"^([A-Z]{3})([0-9][A-Z0-9]{0,4})$", cleaned)
    if m_icao:
        icao_p, num = m_icao.group(1), m_icao.group(2)
        num_stripped = num.lstrip("0") or num
        if icao_p in AIRLINES_ICAO:
            iata_p, airline_name = AIRLINES_ICAO[icao_p]
            alts = [icao_p + num]
            if num_stripped != num:
                alts.append(icao_p + num_stripped)
            return {
                "compact": f"{iata_p}{num_stripped}",
                "display": f"{iata_p} {num_stripped}",
                "iataPrefix": iata_p,
                "icaoPrefix": icao_p,
                "number": num_stripped,
                "callsign": icao_p + num_stripped,
                "altCallsigns": list(dict.fromkeys(alts)),
                "airline": airline_name,
            }
        alts = [icao_p + num]
        if num_stripped != num:
            alts.append(icao_p + num_stripped)
        return {
            "compact": cleaned,
            "display": f"{icao_p} {num}",
            "iataPrefix": "",
            "icaoPrefix": icao_p,
            "number": num,
            "callsign": cleaned,
            "altCallsigns": list(dict.fromkeys(alts)),
            "airline": "",
        }

    m_iata = re.match(r"^([A-Z]{2}|[A-Z][0-9]|[0-9][A-Z])([0-9]{1,4}[A-Z]?)$", cleaned)
    if m_iata:
        iata_p, num = m_iata.group(1), m_iata.group(2)
        num_stripped = num.lstrip("0") or num
        if iata_p in AIRLINES_IATA:
            icao_p, airline_name = AIRLINES_IATA[iata_p]
            alts = [icao_p + num_stripped]
            if num != num_stripped:
                alts.append(icao_p + num)
            return {
                "compact": f"{iata_p}{num_stripped}",
                "display": f"{iata_p} {num_stripped}",
                "iataPrefix": iata_p,
                "icaoPrefix": icao_p,
                "number": num_stripped,
                "callsign": icao_p + num_stripped,
                "altCallsigns": list(dict.fromkeys(alts)),
                "airline": airline_name,
            }
        return {
            "compact": f"{iata_p}{num_stripped}",
            "display": f"{iata_p} {num_stripped}",
            "iataPrefix": iata_p,
            "icaoPrefix": "",
            "number": num_stripped,
            "callsign": cleaned,
            "altCallsigns": [cleaned],
            "airline": "",
        }

    return {
        "compact": cleaned,
        "display": cleaned,
        "iataPrefix": "",
        "icaoPrefix": "",
        "number": "",
        "callsign": cleaned,
        "altCallsigns": [cleaned],
        "airline": "",
    }


def http_get_json(url, headers=None, timeout=REQUEST_TIMEOUT):
    req_headers = {
        "User-Agent": USER_AGENT,
        "Accept": "application/json, text/plain, */*",
    }
    if headers:
        req_headers.update(headers)
    req = urllib.request.Request(url, headers=req_headers, method="GET")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read().decode("utf-8", errors="replace")
            return json.loads(raw)
    except Exception:
        return None


def http_post_json(url, payload, headers=None, timeout=REQUEST_TIMEOUT):
    req_headers = {
        "User-Agent": USER_AGENT,
        "Accept": "application/json",
        "Content-Type": "application/json",
    }
    if headers:
        req_headers.update(headers)
    body = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(url, data=body, headers=req_headers, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read().decode("utf-8", errors="replace")
            return json.loads(raw)
    except Exception:
        return None


def load_optional_keys(state_path):
    keys = {"airlabsKey": "", "aviationstackKey": ""}
    candidates = []
    if state_path:
        candidates.append(state_path)
    default_path = os.path.expanduser("~/.local/state/reticle/flights.json")
    if default_path not in candidates:
        candidates.append(default_path)
    for path in candidates:
        try:
            if os.path.isfile(path):
                with open(path, "r", encoding="utf-8") as fh:
                    data = json.load(fh)
                if isinstance(data, dict):
                    keys["airlabsKey"] = str(data.get("airlabsKey") or "").strip()
                    keys["aviationstackKey"] = str(data.get("aviationstackKey") or "").strip()
                    break
        except Exception:
            continue
    return keys


# =============================================================================
# AIRCRAFT PHOTO RESOLVER (PLANESPOTTERS.NET + WIKIPEDIA FALLBACK)
# =============================================================================
def resolve_aircraft_photo(registration="", hex_code="", wiki_page=""):
    """Zero-key aircraft photo lookup: Planespotters (reg/hex) -> Wikipedia thumbnail."""
    reg = re.sub(r"[^A-Z0-9-]", "", str(registration or "").upper())
    hx = re.sub(r"[^A-F0-9]", "", str(hex_code or "").upper())

    if reg:
        url = f"https://api.planespotters.net/pub/photos/reg/{urllib.parse.quote(reg)}"
        data = http_get_json(url, timeout=REQUEST_TIMEOUT)
        photos = data.get("photos") if isinstance(data, dict) else None
        if isinstance(photos, list) and len(photos) > 0 and isinstance(photos[0], dict):
            p0 = photos[0]
            src = (
                ((p0.get("thumbnail_large") or {}).get("src"))
                or ((p0.get("thumbnail") or {}).get("src"))
                or ""
            )
            if src:
                return str(src), str(p0.get("photographer") or "").strip()

    if hx:
        url = f"https://api.planespotters.net/pub/photos/hex/{urllib.parse.quote(hx)}"
        data = http_get_json(url, timeout=REQUEST_TIMEOUT)
        photos = data.get("photos") if isinstance(data, dict) else None
        if isinstance(photos, list) and len(photos) > 0 and isinstance(photos[0], dict):
            p0 = photos[0]
            src = (
                ((p0.get("thumbnail_large") or {}).get("src"))
                or ((p0.get("thumbnail") or {}).get("src"))
                or ""
            )
            if src:
                return str(src), str(p0.get("photographer") or "").strip()

    if wiki_page:
        url = f"https://en.wikipedia.org/api/rest_v1/page/summary/{urllib.parse.quote(wiki_page)}"
        data = http_get_json(url, timeout=REQUEST_TIMEOUT)
        if isinstance(data, dict):
            thumb = data.get("thumbnail") if isinstance(data.get("thumbnail"), dict) else {}
            if thumb.get("source"):
                return str(thumb["source"]), "Wikimedia"

    return "", ""


# =============================================================================
# TELEMETRY SOURCES (ADS-B.LOL, FR24 PUBLIC FEED, OPTIONAL API KEYS)
# =============================================================================
def query_adsb_lol(callsigns):
    for cs in callsigns:
        cs_clean = re.sub(r"[^A-Z0-9]", "", str(cs or "").upper())
        if not cs_clean:
            continue
        url = f"https://api.adsb.lol/v2/callsign/{urllib.parse.quote(cs_clean)}"
        data = http_get_json(url, timeout=REQUEST_TIMEOUT)
        if not isinstance(data, dict):
            continue
        ac_list = data.get("ac")
        if not isinstance(ac_list, list) or len(ac_list) == 0:
            continue
        ac = ac_list[0]
        if not isinstance(ac, dict):
            continue

        raw_alt = ac.get("alt_baro")
        if raw_alt is None:
            raw_alt = ac.get("alt_geom")
        on_ground = str(raw_alt).lower() == "ground"
        try:
            alt_ft = 0 if on_ground else int(round(float(raw_alt)))
        except Exception:
            alt_ft = 0

        try:
            speed_kts = int(round(float(ac.get("gs") or 0)))
        except Exception:
            speed_kts = 0

        try:
            heading = float(ac.get("track")) if ac.get("track") is not None else None
        except Exception:
            heading = None

        lat = ac.get("lat")
        lon = ac.get("lon")
        try:
            lat = float(lat) if lat is not None else None
            lon = float(lon) if lon is not None else None
        except Exception:
            lat, lon = None, None

        ac_code = str(ac.get("t") or "").strip().upper()
        canon_code, short_name, full_model, _, _ = resolve_aircraft_info(ac_code)

        return {
            "liveAdsb": True,
            "onGround": on_ground,
            "callsign": str(ac.get("flight") or cs_clean).strip().upper(),
            "hex": str(ac.get("hex") or "").strip().upper(),
            "altitudeFt": max(0, alt_ft),
            "speedKts": max(0, speed_kts),
            "headingDeg": heading,
            "registration": str(ac.get("r") or "").strip().upper(),
            "aircraftCode": canon_code,
            "aircraftType": short_name,
            "aircraftModel": full_model,
            "lat": lat,
            "lon": lon,
        }
    return None


def query_adsb_routeset(callsign, lat=0.0, lon=0.0):
    cs_clean = re.sub(r"[^A-Z0-9]", "", str(callsign or "").upper())
    if not cs_clean:
        return None
    payload = {
        "planes": [
            {
                "callsign": cs_clean,
                "lat": float(lat) if lat is not None else 0.0,
                "lng": float(lon) if lon is not None else 0.0,
            }
        ]
    }
    data = http_post_json("https://api.adsb.lol/api/0/routeset", payload, timeout=REQUEST_TIMEOUT)
    if not isinstance(data, list) or len(data) == 0:
        return None
    entry = data[0]
    if not isinstance(entry, dict):
        return None
    codes = str(entry.get("airport_codes") or "").strip().upper()
    if "-" not in codes:
        return None
    parts = [p.strip() for p in codes.split("-") if p.strip()]
    if len(parts) < 2:
        return None
    orig_iata, orig_city, olat, olon = airport_info(parts[0])
    dest_iata, dest_city, dlat, dlon = airport_info(parts[-1])
    if not orig_iata or not dest_iata or orig_iata == dest_iata:
        return None
    return {
        "originIata": orig_iata,
        "originCity": orig_city,
        "originLat": olat,
        "originLon": olon,
        "destIata": dest_iata,
        "destCity": dest_city,
        "destLat": dlat,
        "destLon": dlon,
    }


def query_fr24(flight_query, parsed_code):
    q = urllib.parse.quote(flight_query)
    url = f"https://www.flightradar24.com/v1/search/web/find?query={q}&limit=5"
    data = http_get_json(url, timeout=REQUEST_TIMEOUT)
    if not isinstance(data, dict):
        return None

    results = data.get("results")
    if not isinstance(results, list) or len(results) == 0:
        return None

    target_compact = parsed_code["compact"]
    target_callsign = parsed_code["callsign"]

    live_match = None
    sched_match = None
    for item in results:
        if not isinstance(item, dict):
            continue
        itype = str(item.get("type") or "").lower()
        detail = item.get("detail") if isinstance(item.get("detail"), dict) else {}
        flt = re.sub(r"[^A-Z0-9]", "", str(detail.get("flight") or item.get("label") or "").upper())
        cs = re.sub(r"[^A-Z0-9]", "", str(detail.get("callsign") or "").upper())

        is_match = (
            (target_compact and (flt == target_compact or flt.startswith(target_compact)))
            or (target_callsign and cs == target_callsign)
        )
        if itype == "live" and is_match:
            live_match = item
            break
        elif itype in ("schedule", "flight") and sched_match is None and is_match:
            sched_match = item

    chosen = live_match or sched_match
    if not chosen:
        return None

    out = {}
    detail = chosen.get("detail") if isinstance(chosen.get("detail"), dict) else {}

    if detail.get("operator"):
        op_str = str(detail.get("operator")).strip()
        if op_str.upper() in AIRLINES_ICAO:
            out["airline"] = AIRLINES_ICAO[op_str.upper()][1]
        elif len(op_str) > 3:
            out["airline"] = op_str
    if detail.get("callsign"):
        out["callsign"] = str(detail.get("callsign")).strip().upper()
    if detail.get("reg"):
        out["registration"] = str(detail.get("reg")).strip().upper()
    if detail.get("ac_type"):
        canon, short, full_m, _, _ = resolve_aircraft_info(detail.get("ac_type"))
        out["aircraftCode"] = canon
        out["aircraftType"] = short
        out["aircraftModel"] = full_m

    if detail.get("schd_from"):
        oi, oc, olat, olon = airport_info(detail.get("schd_from"))
        out["originIata"] = oi
        if oc:
            out["originCity"] = oc
        if olat is not None:
            out["originLat"] = olat
            out["originLon"] = olon
    if detail.get("schd_to"):
        di, dc, dlat, dlon = airport_info(detail.get("schd_to"))
        out["destIata"] = di
        if dc:
            out["destCity"] = dc
        if dlat is not None:
            out["destLat"] = dlat
            out["destLon"] = dlon

    if not out.get("originIata") and detail.get("route"):
        m_rt = re.search(r"\b([A-Z]{3})\s*[-–>]\s*([A-Z]{3})\b", str(detail.get("route")).upper())
        if m_rt:
            oi, oc, olat, olon = airport_info(m_rt.group(1))
            di, dc, dlat, dlon = airport_info(m_rt.group(2))
            out["originIata"] = oi
            out["originCity"] = oc
            out["originLat"] = olat
            out["originLon"] = olon
            out["destIata"] = di
            out["destCity"] = dc
            out["destLat"] = dlat
            out["destLon"] = dlon

    if detail.get("lat") is not None and detail.get("lon") is not None:
        try:
            out["lat"] = float(detail.get("lat"))
            out["lon"] = float(detail.get("lon"))
        except Exception:
            pass

    live_id = str(chosen.get("id") or "").strip()
    if chosen.get("type") == "live" and re.match(r"^[0-9a-fA-F]{6,16}$", live_id):
        ch_url = f"https://data-live.flightradar24.com/clickhandler/?flight={urllib.parse.quote(live_id)}"
        ch = http_get_json(ch_url, timeout=REQUEST_TIMEOUT)
        if isinstance(ch, dict):
            airline_obj = ch.get("airline") if isinstance(ch.get("airline"), dict) else {}
            if airline_obj.get("name"):
                out["airline"] = str(airline_obj["name"]).strip()

            ac_obj = ch.get("aircraft") if isinstance(ch.get("aircraft"), dict) else {}
            model_obj = ac_obj.get("model") if isinstance(ac_obj.get("model"), dict) else {}
            if model_obj.get("code"):
                canon, short, full_m, _, _ = resolve_aircraft_info(
                    model_obj["code"], model_obj.get("text") or ""
                )
                out["aircraftCode"] = canon
                out["aircraftType"] = short
                out["aircraftModel"] = full_m
            if ac_obj.get("registration"):
                out["registration"] = str(ac_obj["registration"]).strip().upper()
            if ac_obj.get("hex"):
                out["hex"] = str(ac_obj["hex"]).strip().upper()
            imgs = ac_obj.get("images") if isinstance(ac_obj.get("images"), dict) else {}
            for bucket in ("medium", "thumbnails", "large"):
                arr_img = imgs.get(bucket)
                if isinstance(arr_img, list) and len(arr_img) > 0 and isinstance(arr_img[0], dict):
                    src = str(arr_img[0].get("src") or "").strip()
                    if src:
                        out["aircraftPhotoUrl"] = src
                        if arr_img[0].get("copyright"):
                            out["aircraftPhotographer"] = str(arr_img[0]["copyright"]).strip()
                        break

            ap_obj = ch.get("airport") if isinstance(ch.get("airport"), dict) else {}
            orig_obj = ap_obj.get("origin") if isinstance(ap_obj.get("origin"), dict) else {}
            dest_obj = ap_obj.get("destination") if isinstance(ap_obj.get("destination"), dict) else {}

            orig_code = (orig_obj.get("code") or {}).get("iata") if isinstance(orig_obj.get("code"), dict) else ""
            dest_code = (dest_obj.get("code") or {}).get("iata") if isinstance(dest_obj.get("code"), dict) else ""
            if orig_code:
                out["originIata"] = str(orig_code).strip().upper()
                pos = orig_obj.get("position") if isinstance(orig_obj.get("position"), dict) else {}
                reg = pos.get("region") if isinstance(pos.get("region"), dict) else {}
                out["originCity"] = str(reg.get("city") or airport_info(orig_code)[1]).strip()
                if pos.get("latitude") is not None and pos.get("longitude") is not None:
                    out["originLat"] = float(pos["latitude"])
                    out["originLon"] = float(pos["longitude"])
                info_o = orig_obj.get("info") if isinstance(orig_obj.get("info"), dict) else {}
                if info_o.get("gate"):
                    out["depGate"] = str(info_o["gate"]).strip()
                if info_o.get("terminal"):
                    out["depTerminal"] = str(info_o["terminal"]).strip()

            if dest_code:
                out["destIata"] = str(dest_code).strip().upper()
                pos = dest_obj.get("position") if isinstance(dest_obj.get("position"), dict) else {}
                reg = pos.get("region") if isinstance(pos.get("region"), dict) else {}
                out["destCity"] = str(reg.get("city") or airport_info(dest_code)[1]).strip()
                if pos.get("latitude") is not None and pos.get("longitude") is not None:
                    out["destLat"] = float(pos["latitude"])
                    out["destLon"] = float(pos["longitude"])
                info_d = dest_obj.get("info") if isinstance(dest_obj.get("info"), dict) else {}
                if info_d.get("gate"):
                    out["arrGate"] = str(info_d["gate"]).strip()
                if info_d.get("terminal"):
                    out["arrTerminal"] = str(info_d["terminal"]).strip()

            time_obj = ch.get("time") if isinstance(ch.get("time"), dict) else {}
            sched = time_obj.get("scheduled") if isinstance(time_obj.get("scheduled"), dict) else {}
            real_t = time_obj.get("real") if isinstance(time_obj.get("real"), dict) else {}
            est_t = time_obj.get("estimated") if isinstance(time_obj.get("estimated"), dict) else {}

            dep_ts = real_t.get("departure") or est_t.get("departure") or sched.get("departure")
            arr_ts = real_t.get("arrival") or est_t.get("arrival") or sched.get("arrival")
            if dep_ts:
                out["depIso"] = unix_to_iso(dep_ts)
            if arr_ts:
                out["arrIso"] = unix_to_iso(arr_ts)

            if sched.get("departure") and (real_t.get("departure") or est_t.get("departure")):
                actual_dep = real_t.get("departure") or est_t.get("departure")
                delay_min = int(round((float(actual_dep) - float(sched["departure"])) / 60.0))
                if delay_min > 0:
                    out["delayMin"] = delay_min

            trail = ch.get("trail")
            if isinstance(trail, list) and len(trail) > 0 and isinstance(trail[0], dict):
                t0 = trail[0]
                if t0.get("alt") is not None:
                    try:
                        out["altitudeFt"] = max(0, int(round(float(t0["alt"]))))
                    except Exception:
                        pass
                if t0.get("spd") is not None:
                    try:
                        out["speedKts"] = max(0, int(round(float(t0["spd"]))))
                    except Exception:
                        pass
                if t0.get("hd") is not None:
                    try:
                        out["headingDeg"] = float(t0["hd"])
                    except Exception:
                        pass
                if t0.get("lat") is not None and t0.get("lng") is not None:
                    try:
                        out["lat"] = float(t0["lat"])
                        out["lon"] = float(t0["lng"])
                    except Exception:
                        pass

    return out if out else None


def query_fr24_flight_list(flight_compact):
    if not flight_compact:
        return None
    q = urllib.parse.quote(flight_compact)
    url = (
        f"https://api.flightradar24.com/common/v1/flight/list.json"
        f"?query={q}&fetchBy=flight&page=1&limit=10"
    )
    data = http_get_json(url, timeout=REQUEST_TIMEOUT)
    if not isinstance(data, dict):
        return None
    rows = (
        ((data.get("result") or {}).get("response") or {}).get("data")
        if isinstance(data.get("result"), dict)
        else None
    )
    if not isinstance(rows, list) or len(rows) == 0:
        return None

    now_ts = time.time()
    live_row = None
    upcoming_rows = []
    past_rows = []

    for row in rows:
        if not isinstance(row, dict):
            continue
        status_obj = row.get("status") if isinstance(row.get("status"), dict) else {}
        if status_obj.get("live") is True:
            live_row = row
            break
        t_obj = row.get("time") if isinstance(row.get("time"), dict) else {}
        sched = t_obj.get("scheduled") if isinstance(t_obj.get("scheduled"), dict) else {}
        est = t_obj.get("estimated") if isinstance(t_obj.get("estimated"), dict) else {}
        real_t = t_obj.get("real") if isinstance(t_obj.get("real"), dict) else {}
        dep_ts = real_t.get("departure") or est.get("departure") or sched.get("departure")
        arr_ts = real_t.get("arrival") or est.get("arrival") or sched.get("arrival")
        ref_end = arr_ts or (dep_ts + 7200 if dep_ts else 0)
        if ref_end and ref_end >= now_ts - 1800:
            upcoming_rows.append((dep_ts or ref_end, row))
        else:
            past_rows.append((dep_ts or ref_end or 0, row))

    chosen = live_row
    if chosen is None and upcoming_rows:
        upcoming_rows.sort(key=lambda pair: pair[0])
        chosen = upcoming_rows[0][1]
    if chosen is None and past_rows:
        past_rows.sort(key=lambda pair: pair[0], reverse=True)
        chosen = past_rows[0][1]
    if chosen is None:
        return None

    out = {}
    ident = chosen.get("identification") if isinstance(chosen.get("identification"), dict) else {}
    if ident.get("callsign"):
        out["callsign"] = str(ident["callsign"]).strip().upper()

    airline_obj = chosen.get("airline") if isinstance(chosen.get("airline"), dict) else {}
    if airline_obj.get("name"):
        out["airline"] = str(airline_obj["name"]).strip()

    ac_obj = chosen.get("aircraft") if isinstance(chosen.get("aircraft"), dict) else {}
    model_obj = ac_obj.get("model") if isinstance(ac_obj.get("model"), dict) else {}
    if model_obj.get("code"):
        canon, short, full_m, _, _ = resolve_aircraft_info(
            model_obj["code"], model_obj.get("text") or ""
        )
        out["aircraftCode"] = canon
        out["aircraftType"] = short
        out["aircraftModel"] = full_m
    if ac_obj.get("registration"):
        out["registration"] = str(ac_obj["registration"]).strip().upper()
    if ac_obj.get("hex"):
        out["hex"] = str(ac_obj["hex"]).strip().upper()

    ap_obj = chosen.get("airport") if isinstance(chosen.get("airport"), dict) else {}
    orig_obj = ap_obj.get("origin") if isinstance(ap_obj.get("origin"), dict) else {}
    dest_obj = ap_obj.get("destination") if isinstance(ap_obj.get("destination"), dict) else {}

    orig_code = (orig_obj.get("code") or {}).get("iata") if isinstance(orig_obj.get("code"), dict) else ""
    dest_code = (dest_obj.get("code") or {}).get("iata") if isinstance(dest_obj.get("code"), dict) else ""
    if orig_code:
        out["originIata"] = str(orig_code).strip().upper()
        pos = orig_obj.get("position") if isinstance(orig_obj.get("position"), dict) else {}
        reg = pos.get("region") if isinstance(pos.get("region"), dict) else {}
        out["originCity"] = str(reg.get("city") or airport_info(orig_code)[1]).strip()
        if pos.get("latitude") is not None and pos.get("longitude") is not None:
            out["originLat"] = float(pos["latitude"])
            out["originLon"] = float(pos["longitude"])
        info_o = orig_obj.get("info") if isinstance(orig_obj.get("info"), dict) else {}
        if info_o.get("gate"):
            out["depGate"] = str(info_o["gate"]).strip()
        if info_o.get("terminal"):
            out["depTerminal"] = str(info_o["terminal"]).strip()

    if dest_code:
        out["destIata"] = str(dest_code).strip().upper()
        pos = dest_obj.get("position") if isinstance(dest_obj.get("position"), dict) else {}
        reg = pos.get("region") if isinstance(pos.get("region"), dict) else {}
        out["destCity"] = str(reg.get("city") or airport_info(dest_code)[1]).strip()
        if pos.get("latitude") is not None and pos.get("longitude") is not None:
            out["destLat"] = float(pos["latitude"])
            out["destLon"] = float(pos["longitude"])
        info_d = dest_obj.get("info") if isinstance(dest_obj.get("info"), dict) else {}
        if info_d.get("gate"):
            out["arrGate"] = str(info_d["gate"]).strip()
        if info_d.get("terminal"):
            out["arrTerminal"] = str(info_d["terminal"]).strip()

    t_obj = chosen.get("time") if isinstance(chosen.get("time"), dict) else {}
    sched = t_obj.get("scheduled") if isinstance(t_obj.get("scheduled"), dict) else {}
    est = t_obj.get("estimated") if isinstance(t_obj.get("estimated"), dict) else {}
    real_t = t_obj.get("real") if isinstance(t_obj.get("real"), dict) else {}

    dep_ts = real_t.get("departure") or est.get("departure") or sched.get("departure")
    arr_ts = real_t.get("arrival") or est.get("arrival") or sched.get("arrival")
    if dep_ts:
        out["depIso"] = unix_to_iso(dep_ts)
    if arr_ts:
        out["arrIso"] = unix_to_iso(arr_ts)

    actual_dep = real_t.get("departure") or est.get("departure")
    if sched.get("departure") and actual_dep:
        delay_min = int(round((float(actual_dep) - float(sched["departure"])) / 60.0))
        if delay_min > 0:
            out["delayMin"] = delay_min

    status_obj = chosen.get("status") if isinstance(chosen.get("status"), dict) else {}
    gen_text = str(
        (((status_obj.get("generic") or {}).get("status") or {}).get("text"))
        or status_obj.get("text")
        or ""
    ).lower()
    if "cancel" in gen_text:
        out["status"] = "cancelled"

    return out if out else None


def query_optional_api(flight_compact, keys):
    if not flight_compact:
        return None

    airlabs_key = keys.get("airlabsKey") or ""
    if airlabs_key:
        url = (
            "https://airlabs.co/api/v9/flight?"
            + urllib.parse.urlencode({"flight_iata": flight_compact, "api_key": airlabs_key})
        )
        data = http_get_json(url, timeout=REQUEST_TIMEOUT)
        resp = data.get("response") if isinstance(data, dict) else None
        if isinstance(resp, dict) and resp.get("flight_iata"):
            oi, oc, olat, olon = airport_info(resp.get("dep_iata"))
            di, dc, dlat, dlon = airport_info(resp.get("arr_iata"))
            return {
                "airline": str(resp.get("airline_name") or "").strip(),
                "originIata": oi,
                "originCity": str(resp.get("dep_city") or oc).strip(),
                "originLat": olat,
                "originLon": olon,
                "destIata": di,
                "destCity": str(resp.get("arr_city") or dc).strip(),
                "destLat": dlat,
                "destLon": dlon,
                "depIso": str(resp.get("dep_time_utc") or resp.get("dep_time") or "").strip(),
                "arrIso": str(resp.get("arr_time_utc") or resp.get("arr_time") or "").strip(),
                "depGate": str(resp.get("dep_gate") or "").strip(),
                "depTerminal": str(resp.get("dep_terminal") or "").strip(),
                "arrGate": str(resp.get("arr_gate") or "").strip(),
                "arrTerminal": str(resp.get("arr_terminal") or "").strip(),
                "delayMin": int(resp.get("delayed") or resp.get("dep_delayed") or 0),
                "aircraftCode": str(resp.get("aircraft_icao") or "").strip().upper(),
                "registration": str(resp.get("reg_number") or "").strip().upper(),
            }

    av_key = keys.get("aviationstackKey") or ""
    if av_key:
        url = (
            "http://api.aviationstack.com/v1/flights?"
            + urllib.parse.urlencode({"access_key": av_key, "flight_iata": flight_compact, "limit": 1})
        )
        data = http_get_json(url, timeout=REQUEST_TIMEOUT)
        rows = data.get("data") if isinstance(data, dict) else None
        if isinstance(rows, list) and len(rows) > 0 and isinstance(rows[0], dict):
            row = rows[0]
            dep = row.get("departure") if isinstance(row.get("departure"), dict) else {}
            arr = row.get("arrival") if isinstance(row.get("arrival"), dict) else {}
            al = row.get("airline") if isinstance(row.get("airline"), dict) else {}
            oi, oc, olat, olon = airport_info(dep.get("iata"))
            di, dc, dlat, dlon = airport_info(arr.get("iata"))
            return {
                "airline": str(al.get("name") or "").strip(),
                "originIata": oi,
                "originCity": oc,
                "originLat": olat,
                "originLon": olon,
                "destIata": di,
                "destCity": dc,
                "destLat": dlat,
                "destLon": dlon,
                "depIso": str(dep.get("estimated") or dep.get("scheduled") or "").strip(),
                "arrIso": str(arr.get("estimated") or arr.get("scheduled") or "").strip(),
                "depGate": str(dep.get("gate") or "").strip(),
                "depTerminal": str(dep.get("terminal") or "").strip(),
                "arrGate": str(arr.get("gate") or "").strip(),
                "arrTerminal": str(arr.get("terminal") or "").strip(),
                "delayMin": int(dep.get("delay") or 0),
            }

    return None


# =============================================================================
# DETERMINISTIC PHASE, PROGRESS, COORDINATES & SPEC ENRICHMENT
# =============================================================================
def format_duration_compact(total_minutes):
    mins = max(0, int(round(total_minutes)))
    if mins < 1:
        return "<1m"
    if mins < 60:
        return f"{mins}m"
    hours = mins // 60
    rem = mins % 60
    if hours >= 48:
        days = hours // 24
        rem_h = hours % 24
        return f"{days}d {rem_h}h" if rem_h > 0 else f"{days}d"
    return f"{hours}h {rem}m" if rem > 0 else f"{hours}h"


def enrich_aircraft_and_photo(flight, fetch_photo=True):
    code_hint = flight.get("aircraftCode") or flight.get("aircraftType") or ""
    canon, short_name, full_model, specs, wiki_page = resolve_aircraft_info(
        code_hint, flight.get("aircraftModel") or flight.get("aircraftType") or ""
    )
    if canon:
        flight["aircraftCode"] = canon
    if short_name:
        flight["aircraftType"] = short_name
    if full_model:
        flight["aircraftModel"] = full_model
    if specs:
        flight["aircraftSpecs"] = specs
    elif not isinstance(flight.get("aircraftSpecs"), dict):
        flight["aircraftSpecs"] = {}

    if fetch_photo and not flight.get("aircraftPhotoUrl"):
        reg = flight.get("registration") or ""
        hx = flight.get("hex") or ""
        if reg or hx or wiki_page:
            photo_url, photog = resolve_aircraft_photo(reg, hx, wiki_page)
            if photo_url:
                flight["aircraftPhotoUrl"] = photo_url
                if photog:
                    flight["aircraftPhotographer"] = photog
    return flight


def compute_flight_metrics(flight):
    now = now_utc()
    dep_dt = parse_iso(flight.get("depIso"))
    arr_dt = parse_iso(flight.get("arrIso"))
    delay_min = max(0, int(flight.get("delayMin") or 0))
    live_adsb = bool(flight.get("liveAdsb"))
    alt_ft = int(flight.get("altitudeFt") or 0)
    speed_kts = int(flight.get("speedKts") or 0)
    raw_status = str(flight.get("status") or "").strip().lower()

    # Populate origin/dest coordinates & city names from built-in table if missing
    oi, oc, tbl_olat, tbl_olon = airport_info(flight.get("originIata"))
    di, dc, tbl_dlat, tbl_dlon = airport_info(flight.get("destIata"))
    if oi and not flight.get("originCity") and oc:
        flight["originCity"] = oc
    if di and not flight.get("destCity") and dc:
        flight["destCity"] = dc

    olat = flight.get("originLat") if flight.get("originLat") is not None else tbl_olat
    olon = flight.get("originLon") if flight.get("originLon") is not None else tbl_olon
    dlat = flight.get("destLat") if flight.get("destLat") is not None else tbl_dlat
    dlon = flight.get("destLon") if flight.get("destLon") is not None else tbl_dlon

    flight["originLat"] = round(float(olat), 4) if olat is not None else None
    flight["originLon"] = round(float(olon), 4) if olon is not None else None
    flight["destLat"] = round(float(dlat), 4) if dlat is not None else None
    flight["destLon"] = round(float(dlon), 4) if dlon is not None else None

    eff_dep = dep_dt
    eff_arr = arr_dt
    if eff_dep and eff_arr and eff_arr <= eff_dep:
        eff_arr = eff_arr + datetime.timedelta(days=1)

    live_lat = flight.get("lat")
    live_lon = flight.get("lon")
    airborne = (live_adsb or (live_lat is not None and live_lon is not None)) and (
        alt_ft > 300 or speed_kts > 60
    )

    # 1. Determine status
    if raw_status == "cancelled":
        status = "cancelled"
    elif airborne:
        status = "delayed" if delay_min >= 15 else "in_flight"
    elif eff_dep and eff_arr:
        if now >= eff_arr:
            status = "landed"
        elif now >= eff_dep:
            status = "delayed" if delay_min >= 15 else "in_flight"
        elif (eff_dep - now).total_seconds() <= 45 * 60:
            status = "delayed" if delay_min >= 15 else "boarding"
        else:
            status = "delayed" if delay_min >= 15 else "scheduled"
    elif raw_status in ("scheduled", "boarding", "in_flight", "landed", "delayed"):
        status = raw_status
    else:
        status = "delayed" if delay_min >= 15 else "scheduled"

    # 2. Compute normalized progress (0.0..1.0)
    progress = 0.0
    if status == "landed":
        progress = 1.0
    elif status == "cancelled":
        progress = 0.0
    elif (
        airborne
        and live_lat is not None
        and live_lon is not None
        and olat is not None
        and dlat is not None
    ):
        d_from = haversine_km(olat, olon, float(live_lat), float(live_lon))
        d_to = haversine_km(float(live_lat), float(live_lon), dlat, dlon)
        total = d_from + d_to
        progress = max(0.02, min(0.98, d_from / total)) if total > 1.0 else 0.5
    elif eff_dep and eff_arr and now >= eff_dep:
        total_sec = max(60.0, (eff_arr - eff_dep).total_seconds())
        elapsed_sec = (now - eff_dep).total_seconds()
        progress = max(0.02, min(0.98, elapsed_sec / total_sec))
    elif airborne:
        progress = max(0.05, min(0.95, float(flight.get("progress") or 0.5)))
    else:
        progress = 0.0

    # 3. Great-circle route waypoints + Follow-the-Plane currentLat / currentLon / headingDeg
    route_pts = build_route_points(olat, olon, dlat, dlon, count=20)
    flight["routePoints"] = route_pts

    cur_lat = None
    cur_lon = None
    heading = flight.get("headingDeg")

    if live_adsb and live_lat is not None and live_lon is not None:
        cur_lat = float(live_lat)
        cur_lon = float(live_lon)
        if heading is None and dlat is not None and dlon is not None:
            heading = gc_bearing(cur_lat, cur_lon, dlat, dlon)
    elif olat is not None and olon is not None and dlat is not None and dlon is not None:
        cur_lat, cur_lon = gc_interpolate(olat, olon, dlat, dlon, progress)
        if progress >= 0.98:
            p_prev_lat, p_prev_lon = gc_interpolate(olat, olon, dlat, dlon, 0.96)
            heading = gc_bearing(p_prev_lat, p_prev_lon, dlat, dlon)
        else:
            p_next_lat, p_next_lon = gc_interpolate(olat, olon, dlat, dlon, min(1.0, progress + 0.02))
            heading = gc_bearing(cur_lat, cur_lon, p_next_lat, p_next_lon)
    elif olat is not None and olon is not None:
        cur_lat, cur_lon = float(olat), float(olon)
        heading = 90.0

    flight["currentLat"] = round(cur_lat, 4) if cur_lat is not None else None
    flight["currentLon"] = round(cur_lon, 4) if cur_lon is not None else None
    flight["headingDeg"] = round(float(heading), 1) if heading is not None else 90.0

    # 4. Compute clean countdown text
    if status == "cancelled":
        countdown = "Cancelled"
    elif status == "landed":
        countdown = "Landed"
    elif airborne or (eff_dep and eff_arr and eff_dep <= now < eff_arr):
        if eff_arr and eff_arr > now:
            rem_min = (eff_arr - now).total_seconds() / 60.0
            countdown = f"{format_duration_compact(rem_min)} left"
        elif (
            airborne
            and cur_lat is not None
            and cur_lon is not None
            and dlat is not None
            and speed_kts > 80
        ):
            rem_km = haversine_km(cur_lat, cur_lon, dlat, dlon)
            rem_min = (rem_km / (speed_kts * 1.852)) * 60.0
            countdown = f"{format_duration_compact(rem_min)} left"
        else:
            countdown = "In flight"
    elif eff_dep and now < eff_dep:
        until_min = (eff_dep - now).total_seconds() / 60.0
        if until_min <= 5:
            countdown = "Boarding"
        else:
            countdown = f"in {format_duration_compact(until_min)}"
    else:
        countdown = "Scheduled"

    flight["status"] = status
    flight["progress"] = round(progress, 4)
    flight["countdownText"] = countdown
    flight["delayMin"] = delay_min
    return flight


# =============================================================================
# CLI COMMANDS
# =============================================================================
def lookup_flight(raw_flight_no, state_path=None):
    parsed = parse_flight_code(raw_flight_no)
    if not parsed["compact"]:
        return {"ok": False, "error": "Invalid flight number"}

    keys = load_optional_keys(state_path)

    result = {
        "ok": True,
        "found": False,
        "source": "deterministic",
        "flightNumber": parsed["display"],
        "flightCompact": parsed["compact"],
        "callsign": parsed["callsign"],
        "hex": "",
        "airline": parsed["airline"],
        "originIata": "",
        "originCity": "",
        "originLat": None,
        "originLon": None,
        "destIata": "",
        "destCity": "",
        "destLat": None,
        "destLon": None,
        "currentLat": None,
        "currentLon": None,
        "routePoints": [],
        "depIso": "",
        "arrIso": "",
        "depGate": "",
        "depTerminal": "",
        "arrGate": "",
        "arrTerminal": "",
        "status": "scheduled",
        "delayMin": 0,
        "progress": 0.0,
        "altitudeFt": 0,
        "speedKts": 0,
        "headingDeg": None,
        "registration": "",
        "aircraftType": "",
        "aircraftCode": "",
        "aircraftModel": "",
        "aircraftPhotoUrl": "",
        "aircraftPhotographer": "",
        "aircraftSpecs": {},
        "liveAdsb": False,
        "lat": None,
        "lon": None,
        "lastUpdatedMs": now_ms(),
    }

    # 1. Schedule & route lookup (FR24 search + schedule list)
    fr24_search = query_fr24(parsed["compact"], parsed)
    fr24_list = query_fr24_flight_list(parsed["compact"])

    callsign_candidates = list(parsed["altCallsigns"])
    for src_data in (fr24_search, fr24_list):
        if not src_data:
            continue
        result["found"] = True
        result["source"] = "fr24"
        cs_found = src_data.get("callsign")
        if cs_found and cs_found not in callsign_candidates:
            callsign_candidates.insert(0, cs_found)
        for field in (
            "airline",
            "callsign",
            "hex",
            "originIata",
            "originCity",
            "destIata",
            "destCity",
            "depIso",
            "arrIso",
            "depGate",
            "depTerminal",
            "arrGate",
            "arrTerminal",
            "registration",
            "aircraftCode",
            "aircraftType",
            "aircraftModel",
            "aircraftPhotoUrl",
            "aircraftPhotographer",
        ):
            if src_data.get(field) and (
                not result.get(field) or field in ("callsign", "depGate", "depTerminal", "arrGate", "arrTerminal")
            ):
                result[field] = src_data[field]
        for coord_f in ("originLat", "originLon", "destLat", "destLon", "headingDeg"):
            if src_data.get(coord_f) is not None and result.get(coord_f) is None:
                result[coord_f] = src_data[coord_f]
        if src_data.get("delayMin"):
            result["delayMin"] = int(src_data["delayMin"])
        if src_data.get("status") == "cancelled":
            result["status"] = "cancelled"
        if result["altitudeFt"] == 0 and src_data.get("altitudeFt"):
            result["altitudeFt"] = int(src_data["altitudeFt"])
        if result["speedKts"] == 0 and src_data.get("speedKts"):
            result["speedKts"] = int(src_data["speedKts"])
        if result["lat"] is None and src_data.get("lat") is not None:
            result["lat"] = src_data["lat"]
            result["lon"] = src_data["lon"]
        if (result["altitudeFt"] > 300 or result["speedKts"] > 60) and result["lat"] is not None:
            result["liveAdsb"] = True

    # 2. Live airborne ADS-B lookup (adsb.lol)
    adsb = query_adsb_lol(callsign_candidates)
    if adsb:
        result["found"] = True
        result["source"] = "adsb.lol+fr24" if (fr24_search or fr24_list) else "adsb.lol"
        result["liveAdsb"] = True
        result["callsign"] = adsb.get("callsign") or result["callsign"]
        if adsb.get("hex"):
            result["hex"] = adsb["hex"]
        result["altitudeFt"] = adsb.get("altitudeFt", 0)
        result["speedKts"] = adsb.get("speedKts", 0)
        if adsb.get("headingDeg") is not None:
            result["headingDeg"] = adsb["headingDeg"]
        if adsb.get("registration"):
            result["registration"] = adsb["registration"]
        if adsb.get("aircraftCode"):
            result["aircraftCode"] = adsb["aircraftCode"]
        if adsb.get("aircraftType"):
            result["aircraftType"] = adsb["aircraftType"]
        if adsb.get("aircraftModel"):
            result["aircraftModel"] = adsb["aircraftModel"]
        if adsb.get("lat") is not None:
            result["lat"] = adsb["lat"]
            result["lon"] = adsb["lon"]

    # 3. Free zero-key route fallback via adsb.lol routeset
    if (not result["originIata"] or not result["destIata"]) and result["callsign"]:
        rt = query_adsb_routeset(result["callsign"], result["lat"], result["lon"])
        if rt:
            result["found"] = True
            for k in ("originIata", "originCity", "originLat", "originLon", "destIata", "destCity", "destLat", "destLon"):
                if rt.get(k) is not None and not result.get(k):
                    result[k] = rt[k]

    # 4. Optional user API key fallback (AirLabs / AviationStack)
    if (not result["originIata"] or not result["depIso"]) and (
        keys.get("airlabsKey") or keys.get("aviationstackKey")
    ):
        opt = query_optional_api(parsed["compact"], keys)
        if opt:
            result["found"] = True
            for field, val in opt.items():
                if val is not None and val != "" and not result.get(field):
                    result[field] = val

    enrich_aircraft_and_photo(result, fetch_photo=True)
    compute_flight_metrics(result)
    return result


def refresh_state_file(state_path):
    if not state_path or not os.path.isfile(state_path):
        return {"ok": True, "flights": [], "updatedCount": 0, "refreshedAtMs": now_ms()}

    try:
        with open(state_path, "r", encoding="utf-8") as fh:
            state = json.load(fh)
    except Exception as exc:
        return {"ok": False, "error": f"Failed to read state JSON: {exc}", "flights": []}

    flights = state.get("flights") if isinstance(state, dict) else []
    if not isinstance(flights, list):
        flights = []

    keys = {
        "airlabsKey": str(state.get("airlabsKey") or "").strip() if isinstance(state, dict) else "",
        "aviationstackKey": str(state.get("aviationstackKey") or "").strip() if isinstance(state, dict) else "",
    }

    updated_flights = []
    updated_count = 0

    for entry in flights:
        if not isinstance(entry, dict):
            continue
        f = dict(entry)
        prev_reg = str(f.get("registration") or "").strip().upper()
        parsed = parse_flight_code(f.get("flightNumber") or f.get("callsign") or "")
        status_prev = str(f.get("status") or "").lower()

        skip_net = status_prev == "cancelled"
        arr_dt = parse_iso(f.get("arrIso"))
        if arr_dt and (now_utc() - arr_dt).total_seconds() > 3 * 3600:
            skip_net = True

        if not skip_net and parsed["compact"]:
            callsigns = list(parsed["altCallsigns"])
            saved_cs = str(f.get("callsign") or "").strip().upper()
            if saved_cs and saved_cs not in callsigns:
                callsigns.insert(0, saved_cs)

            adsb = query_adsb_lol(callsigns)
            if adsb:
                f["liveAdsb"] = True
                f["altitudeFt"] = adsb.get("altitudeFt", 0)
                f["speedKts"] = adsb.get("speedKts", 0)
                if adsb.get("headingDeg") is not None:
                    f["headingDeg"] = adsb["headingDeg"]
                if adsb.get("registration"):
                    f["registration"] = adsb["registration"]
                if adsb.get("hex"):
                    f["hex"] = adsb["hex"]
                if adsb.get("aircraftType"):
                    f["aircraftType"] = adsb["aircraftType"]
                if adsb.get("aircraftCode"):
                    f["aircraftCode"] = adsb["aircraftCode"]
                if adsb.get("aircraftModel"):
                    f["aircraftModel"] = adsb["aircraftModel"]
                if adsb.get("lat") is not None:
                    f["lat"] = adsb["lat"]
                    f["lon"] = adsb["lon"]
                if adsb.get("callsign"):
                    f["callsign"] = adsb["callsign"]
                updated_count += 1
            else:
                f["liveAdsb"] = False

            need_sched = (
                not f.get("originIata")
                or not f.get("destIata")
                or not f.get("depGate")
                or not f.get("depIso")
                or not f.get("aircraftCode")
            )
            if need_sched or f.get("liveAdsb") or status_prev in ("in_flight", "boarding", "delayed"):
                fr24 = query_fr24(parsed["compact"], parsed) or query_fr24_flight_list(parsed["compact"])
                if fr24:
                    if fr24.get("callsign") and not f.get("liveAdsb"):
                        new_cs = fr24["callsign"]
                        f["callsign"] = new_cs
                        if new_cs not in callsigns:
                            adsb_retry = query_adsb_lol([new_cs])
                            if adsb_retry:
                                f["liveAdsb"] = True
                                f["altitudeFt"] = adsb_retry.get("altitudeFt", 0)
                                f["speedKts"] = adsb_retry.get("speedKts", 0)
                                if adsb_retry.get("headingDeg") is not None:
                                    f["headingDeg"] = adsb_retry["headingDeg"]
                                if adsb_retry.get("lat") is not None:
                                    f["lat"] = adsb_retry["lat"]
                                    f["lon"] = adsb_retry["lon"]
                    for field in (
                        "airline",
                        "hex",
                        "registration",
                        "originIata",
                        "originCity",
                        "destIata",
                        "destCity",
                        "depGate",
                        "depTerminal",
                        "arrGate",
                        "arrTerminal",
                        "aircraftType",
                        "aircraftCode",
                        "aircraftModel",
                        "aircraftPhotoUrl",
                        "aircraftPhotographer",
                    ):
                        if fr24.get(field) and (
                            not f.get(field) or field in ("depGate", "depTerminal", "arrGate", "arrTerminal")
                        ):
                            f[field] = fr24[field]
                    for cf in ("originLat", "originLon", "destLat", "destLon"):
                        if fr24.get(cf) is not None and f.get(cf) is None:
                            f[cf] = fr24[cf]
                    if fr24.get("depIso") and not f.get("depIso"):
                        f["depIso"] = fr24["depIso"]
                    if fr24.get("arrIso") and not f.get("arrIso"):
                        f["arrIso"] = fr24["arrIso"]
                    if fr24.get("delayMin"):
                        f["delayMin"] = int(fr24["delayMin"])
                    if fr24.get("altitudeFt") and not f.get("liveAdsb"):
                        f["altitudeFt"] = int(fr24["altitudeFt"])
                    if fr24.get("speedKts") and not f.get("liveAdsb"):
                        f["speedKts"] = int(fr24["speedKts"])
                    if fr24.get("headingDeg") is not None and not f.get("liveAdsb"):
                        f["headingDeg"] = fr24["headingDeg"]
                    if fr24.get("lat") is not None and not f.get("liveAdsb"):
                        f["lat"] = fr24["lat"]
                        f["lon"] = fr24["lon"]
                    if (int(f.get("altitudeFt") or 0) > 300 or int(f.get("speedKts") or 0) > 60) and f.get("lat") is not None:
                        f["liveAdsb"] = True
                    if fr24.get("status") == "cancelled":
                        f["status"] = "cancelled"
                    updated_count += 1

            if (not f.get("originIata") or not f.get("destIata")) and parsed["callsign"]:
                rt = query_adsb_routeset(parsed["callsign"], f.get("lat"), f.get("lon"))
                if rt:
                    for k in ("originIata", "originCity", "originLat", "originLon", "destIata", "destCity", "destLat", "destLon"):
                        if rt.get(k) is not None and not f.get(k):
                            f[k] = rt[k]

            if (not f.get("originIata") or not f.get("depIso")) and (
                keys["airlabsKey"] or keys["aviationstackKey"]
            ):
                opt = query_optional_api(parsed["compact"], keys)
                if opt:
                    for field, val in opt.items():
                        if val is not None and val != "" and not f.get(field):
                            f[field] = val

        # Only fetch aircraft photo if uncached or registration newly discovered
        new_reg = str(f.get("registration") or "").strip().upper()
        need_photo = (not f.get("aircraftPhotoUrl")) or (new_reg and new_reg != prev_reg)
        if new_reg and new_reg != prev_reg:
            f["aircraftPhotoUrl"] = ""
        enrich_aircraft_and_photo(f, fetch_photo=need_photo)

        f["lastUpdatedMs"] = now_ms()
        compute_flight_metrics(f)
        updated_flights.append(f)

    return {
        "ok": True,
        "flights": updated_flights,
        "updatedCount": updated_count,
        "refreshedAtMs": now_ms(),
    }


def main():
    try:
        if len(sys.argv) < 3:
            print(
                json.dumps(
                    {
                        "ok": False,
                        "error": "Usage: flight_tracker.py <lookup|refresh> <FLIGHT_NO|STATE_JSON_PATH>",
                    }
                )
            )
            return 0

        mode = sys.argv[1].strip().lower()
        arg = sys.argv[2].strip()
        extra = sys.argv[3].strip() if len(sys.argv) > 3 else None

        if mode == "lookup":
            out = lookup_flight(arg, extra)
            print(json.dumps(out, ensure_ascii=False))
            return 0
        if mode == "refresh":
            out = refresh_state_file(arg)
            print(json.dumps(out, ensure_ascii=False))
            return 0

        print(json.dumps({"ok": False, "error": f"Unknown mode: {mode}"}))
        return 0
    except Exception as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))
        return 0


if __name__ == "__main__":
    sys.exit(main())
