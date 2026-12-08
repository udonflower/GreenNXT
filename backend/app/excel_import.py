import csv
from datetime import datetime, timedelta, timezone
import io
import re
from typing import Dict, List, Optional
import xml.etree.ElementTree as ET
import zipfile

from .models import OperatingMode, TelemetryInput

_NS = {"s": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}


def _col_index(cell_ref: str) -> int:
    """Convert Excel column letters (e.g. 'A1', 'F12') into 0-based column index."""
    letters = re.match(r"([A-Za-z]+)", cell_ref or "")
    if not letters:
        return 0
    idx = 0
    for ch in letters.group(1).upper():
        idx = idx * 26 + (ord(ch) - ord("A") + 1)
    return idx - 1


def _parse_xlsx_rows(raw_bytes: bytes) -> List[List[str]]:
    with zipfile.ZipFile(io.BytesIO(raw_bytes)) as zf:
        shared_strings: List[str] = []
        if "xl/sharedStrings.xml" in zf.namelist():
            ss_root = ET.fromstring(zf.read("xl/sharedStrings.xml"))
            for si in ss_root.findall("s:si", _NS):
                shared_strings.append(
                    "".join(t.text or "" for t in si.findall(".//s:t", _NS))
                )

        sheet_name = "xl/worksheets/sheet1.xml"
        if sheet_name not in zf.namelist():
            sheets = sorted(
                n
                for n in zf.namelist()
                if n.startswith("xl/worksheets/sheet") and n.endswith(".xml")
            )
            if not sheets:
                raise ValueError("No worksheet found inside .xlsx file.")
            sheet_name = sheets[0]

        root = ET.fromstring(zf.read(sheet_name))
        rows: List[List[str]] = []
        for row_el in root.findall(".//s:row", _NS):
            cells: Dict[int, str] = {}
            max_col = -1
            for c in row_el.findall("s:c", _NS):
                col = _col_index(c.attrib.get("r", "A1"))
                max_col = max(max_col, col)
                cell_type = c.attrib.get("t", "")
                if cell_type == "inlineStr":
                    val = "".join(t.text or "" for t in c.findall(".//s:t", _NS))
                else:
                    v_el = c.find("s:v", _NS)
                    raw_val = v_el.text if v_el is not None and v_el.text is not None else ""
                    if cell_type == "s" and raw_val != "":
                        idx = int(raw_val)
                        val = shared_strings[idx] if 0 <= idx < len(shared_strings) else ""
                    else:
                        val = raw_val
                cells[col] = val.strip()
            if max_col >= 0:
                row_list = [cells.get(i, "") for i in range(max_col + 1)]
                if any(cell != "" for cell in row_list):
                    rows.append(row_list)
        return rows


def _parse_csv_rows(raw_bytes: bytes) -> List[List[str]]:
    text = raw_bytes.decode("utf-8-sig", errors="replace")
    reader = csv.reader(io.StringIO(text))
    return [[c.strip() for c in r] for r in reader if any(c.strip() for c in r)]


def _normalize_header(h: str) -> str:
    return re.sub(r"[^a-z0-9]+", " ", h.lower()).strip()


def _map_columns(headers: List[str]) -> Dict[str, int]:
    mapping: Dict[str, int] = {}
    for i, raw in enumerate(headers):
        h = _normalize_header(raw)
        if not h:
            continue
        if "time" in h or "date" in h:
            mapping.setdefault("timestamp", i)
        elif "temp" in h:
            mapping.setdefault("temperature", i)
        elif "humid" in h or h == "rh":
            mapping.setdefault("humidity", i)
        elif "co2" in h or "carbon" in h:
            mapping.setdefault("co2_level", i)
        elif "occ" in h:
            mapping.setdefault("occupancy", i)
        elif "power" in h or "load" in h or "kw" in h:
            mapping.setdefault("active_load_kw", i)
        elif "current" in h or "amp" in h:
            mapping.setdefault("hvac_current_a", i)
    return mapping


def _parse_float(val: str) -> Optional[float]:
    cleaned = re.sub(r"[^0-9eE.+\-]", "", val.strip())
    if not cleaned:
        return None
    try:
        return float(cleaned)
    except ValueError:
        return None


def _parse_occupancy(val: str) -> int:
    low = val.strip().lower()
    if low in {"1", "true", "yes", "occupied", "busy", "y"}:
        return 1
    if low in {"0", "false", "no", "vacant", "empty", "n", ""}:
        return 0
    num = _parse_float(low)
    return 1 if (num is not None and num >= 0.5) else 0


def _parse_timestamp(val: str, fallback: datetime) -> datetime:
    s = val.strip()
    if not s:
        return fallback
    # Excel serial date number (days since 1899-12-30)
    num = _parse_float(s)
    if num is not None and 20000.0 <= num <= 80000.0:
        return datetime(1899, 12, 30, tzinfo=timezone.utc) + timedelta(days=num)
    for fmt in (
        "%Y-%m-%dT%H:%M:%SZ",
        "%Y-%m-%d %H:%M:%S",
        "%Y-%m-%d %H:%M",
        "%d/%m/%Y %H:%M",
        "%m/%d/%Y %H:%M",
        "%Y-%m-%d",
        "%H:%M",
    ):
        try:
            dt = datetime.strptime(s, fmt)
            if fmt == "%H:%M":
                dt = fallback.replace(hour=dt.hour, minute=dt.minute, second=0, microsecond=0)
            return dt.replace(tzinfo=timezone.utc)
        except ValueError:
            continue
    try:
        return datetime.fromisoformat(s.replace("Z", "+00:00"))
    except ValueError:
        return fallback


def parse_user_data_file(filename: str, raw_bytes: bytes) -> List[TelemetryInput]:
    """Parse an uploaded .xlsx or .csv file matching GreenNXT User Data.xlsx."""
    lower = filename.lower()
    if lower.endswith(".xlsx"):
        rows = _parse_xlsx_rows(raw_bytes)
    elif lower.endswith(".csv"):
        rows = _parse_csv_rows(raw_bytes)
    else:
        raise ValueError("Unsupported file format. Please upload an .xlsx or .csv file.")

    if len(rows) < 2:
        raise ValueError("The uploaded file has no data rows beneath the header.")

    col_map = _map_columns(rows[0])
    required = ("temperature", "humidity", "co2_level", "active_load_kw")
    missing = [k for k in required if k not in col_map]
    if missing:
        raise ValueError(
            f"Missing required columns: {', '.join(missing)}. "
            "Please use the GreenNXT User Data.xlsx template."
        )

    base_ts = datetime.now(timezone.utc)
    records: List[TelemetryInput] = []

    for row_idx, row in enumerate(rows[1:]):
        def get_cell(key: str) -> str:
            c_idx = col_map.get(key)
            if c_idx is None or c_idx >= len(row):
                return ""
            return row[c_idx]

        temp = _parse_float(get_cell("temperature"))
        hum = _parse_float(get_cell("humidity"))
        co2 = _parse_float(get_cell("co2_level"))
        load = _parse_float(get_cell("active_load_kw"))
        if temp is None or hum is None or co2 is None or load is None:
            continue

        occ = _parse_occupancy(get_cell("occupancy"))
        curr = _parse_float(get_cell("hvac_current_a"))
        ts = _parse_timestamp(
            get_cell("timestamp"),
            base_ts + timedelta(minutes=15 * row_idx),
        )

        records.append(
            TelemetryInput(
                timestamp=ts,
                building_id="Bangunan_Setia_1",
                zone_id="Zone_01",
                temperature=temp,
                humidity=hum,
                co2_level=co2,
                occupancy=occ,
                active_load_kw=load,
                hvac_current_a=curr,
                mode=OperatingMode.USER_DATA,
            )
        )

    if not records:
        raise ValueError(
            "No valid numeric sensor rows found. Please fill in Temperature, Humidity, CO2, Occupancy, and Active Power Load."
        )
    return records
