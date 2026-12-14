"""Schedulr read-only local monitoring collector (Phase 3)."""
import argparse
from datetime import datetime, timezone
import json
import os
import platform
import time

import psutil


def percentage(value):
    return round(max(0.0, min(100.0, value)), 2)


def rate(current, previous, seconds):
    return round(max(0, current - previous) / seconds, 2)


def process_snapshot(include_io=False):
    # Include process start time so a reused PID is not mistaken for the old process.
    rows = {}
    # psutil 6+ caches Process instances, including creation time.
    psutil.process_iter.cache_clear()
    for proc in psutil.process_iter(['pid', 'name', 'create_time', 'cpu_times', 'memory_info'], ad_value=None):
        try:
            info = proc.info
            if info['name'] in ('System Idle Process',) or info['pid'] == 0:
                continue
            if info['create_time'] is None:
                continue
            times = info['cpu_times']
            memory = info['memory_info']
            io = None
            if include_io:
                try:
                    io = proc.io_counters()
                except (psutil.Error, OSError, NotImplementedError):
                    pass
            rows[(info['pid'], info['create_time'])] = {
                'pid': info['pid'], 'name': info['name'] or '(unknown)',
                'cpu_seconds': None if times is None else times.user + times.system,
                'memory_bytes': None if memory is None else memory.rss,
                'observed_at': time.monotonic(),
                'read_bytes': None if io is None else io.read_bytes,
                'write_bytes': None if io is None else io.write_bytes,
            }
        except (psutil.NoSuchProcess, psutil.AccessDenied):
            continue
    return rows


class Collector:
    def __init__(self, include_catalog=False):
        self.include_catalog = include_catalog
        self.logical_cpus = psutil.cpu_count(logical=True) or 1
        self.disk_path = os.environ.get('SystemDrive', 'C:') + '\\' if os.name == 'nt' else '/'
        self.previous_processes = process_snapshot(self.include_catalog)
        self.previous_net = psutil.net_io_counters()
        self.previous_net_time = time.monotonic()
        psutil.cpu_percent(interval=None)
        psutil.cpu_percent(interval=None, percpu=True)

    def sample(self):
        cpu = psutil.cpu_percent(interval=None)
        cores = psutil.cpu_percent(interval=None, percpu=True)
        memory = psutil.virtual_memory()
        disk = psutil.disk_usage(self.disk_path)
        net = psutil.net_io_counters()
        net_time = time.monotonic()
        elapsed = max(net_time - self.previous_net_time, 0.001)
        upload = download = None
        if net is not None and self.previous_net is not None:
            upload = rate(net.bytes_sent, self.previous_net.bytes_sent, elapsed)
            download = rate(net.bytes_recv, self.previous_net.bytes_recv, elapsed)
        self.previous_net, self.previous_net_time = net, net_time
        current = process_snapshot(self.include_catalog)
        processes = []
        catalog = []
        for key, row in current.items():
            old = self.previous_processes.get(key)
            cpu_percent = None
            if old and old['cpu_seconds'] is not None and row['cpu_seconds'] is not None:
                seconds = max(row['observed_at'] - old['observed_at'], 0.001)
                cpu_percent = percentage(100 * (row['cpu_seconds'] - old['cpu_seconds']) / seconds / self.logical_cpus)
            processes.append({'pid': row['pid'], 'name': row['name'], 'cpu_percent': cpu_percent,
                              'memory_bytes': row['memory_bytes']})
            if self.include_catalog and key[1] > 0:
                def io_rate(field):
                    if old is None or old[field] is None or row[field] is None:
                        return None
                    return rate(row[field], old[field], max(row['observed_at'] - old['observed_at'], 0.001))
                catalog.append({**processes[-1], 'name': row['name'][:160],
                                'started_ms': int(key[1] * 1000),
                                'read_bytes_per_sec': io_rate('read_bytes'),
                                'write_bytes_per_sec': io_rate('write_bytes')})
        self.previous_processes = current
        pids = psutil.pids()
        snapshot = {
            'schema_version': 1,
            'collected_at': datetime.now(timezone.utc).isoformat(),
            'platform': platform.system(),
            'cpu_percent': percentage(cpu),
            'logical_cpu_count': self.logical_cpus,
            'logical_cpu_percent': [percentage(x) for x in cores],
            'memory_total_bytes': memory.total,
            'memory_used_bytes': memory.total - memory.available,
            'memory_percent': percentage(memory.percent),
            'disk_path': self.disk_path,
            'disk_total_bytes': disk.total,
            'disk_used_bytes': disk.used,
            'disk_percent': percentage(disk.percent),
            'network_upload_bytes_per_sec': upload,
            'network_download_bytes_per_sec': download,
            'uptime_seconds': max(0, int(time.time() - psutil.boot_time())),
            'process_count': len(pids),
            # The database contract expects arrays, but they stay empty unless
            # the user explicitly enables process-detail sharing.
            'top_cpu': [],
            'top_memory': [],
        }

        # Process names, PIDs and per-process resource readings are all opt-in.
        # Keep the default snapshot limited to system-level telemetry.
        if self.include_catalog:
            snapshot.update(
                top_cpu=sorted(
                    (p for p in processes if p['cpu_percent'] is not None),
                    key=lambda p: p['cpu_percent'],
                    reverse=True,
                )[:10],
                top_memory=sorted(
                    (p for p in processes if p['memory_bytes'] is not None),
                    key=lambda p: p['memory_bytes'],
                    reverse=True,
                )[:10],
                process_catalog=sorted(catalog, key=lambda p: p['pid'])[:1024],
                catalog_truncated=len(catalog) > 1024,
                process_ids=sorted(pids)[:8192],
                process_ids_complete=len(pids) <= 8192,
            )
        return snapshot


def human_readable(s):
    gib = 1024 ** 3
    def speed(v):
        return 'Unavailable' if v is None else f'{v / 1024:.1f} KiB/s'
    print(f"\n=== Schedulr | LOCAL snapshot | {s['collected_at']} ===")
    print(f"CPU: {s['cpu_percent']:.1f}% | Logical CPUs: {s['logical_cpu_count']}")
    print('Per logical CPU: ' + ', '.join(f'{v:.1f}%' for v in s['logical_cpu_percent']))
    print(f"RAM: {s['memory_used_bytes']/gib:.2f} / {s['memory_total_bytes']/gib:.2f} GiB ({s['memory_percent']:.1f}%)")
    print(f"Disk {s['disk_path']}: {s['disk_used_bytes']/gib:.2f} / {s['disk_total_bytes']/gib:.2f} GiB ({s['disk_percent']:.1f}%)")
    print(f"Network: UP {speed(s['network_upload_bytes_per_sec'])} | DOWN {speed(s['network_download_bytes_per_sec'])}")
    print(f"Uptime: {s['uptime_seconds']/3600:.2f} hours | Processes: {s['process_count']}")
    for title, rows in [
        ('Top CPU processes', s.get('top_cpu', [])),
        ('Top memory processes', s.get('top_memory', [])),
    ]:
        print(f'\n{title} (accessible processes only)')
        if not rows:
            print('Not shared in this system-only snapshot.')
            continue
        print(f'{"PID":>7}  {"Name":<34} {"CPU %":>8} {"RAM MiB":>10}')
        for p in rows:
            cpu = 'N/A' if p['cpu_percent'] is None else f"{p['cpu_percent']:.2f}"
            ram = 'N/A' if p['memory_bytes'] is None else f"{p['memory_bytes']/1024**2:.1f}"
            print(f"{p['pid']:>7}  {p['name'][:34]:<34} {cpu:>8} {ram:>10}")
    print('Local only; no cloud connection yet.', flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--interval', type=float, default=5, help='Seconds between samples (1–60)')
    parser.add_argument('--once', action='store_true', help='Collect one snapshot and exit')
    parser.add_argument('--json', action='store_true', help='Print JSON snapshots instead of tables')
    args = parser.parse_args()
    if not 1 <= args.interval <= 60:
        parser.error('--interval must be between 1 and 60 seconds')
    try:
        collector = Collector()
        while True:
            time.sleep(args.interval)
            snapshot = collector.sample()
            if args.json:
                print(json.dumps(snapshot, allow_nan=False), flush=True)
            else:
                human_readable(snapshot)
            if args.once:
                break
    except KeyboardInterrupt:
        if not args.json:
            print('\nMonitoring stopped.')
    except (OSError, psutil.Error) as error:
        parser.exit(1, f'Monitoring failed: {error}\n')


if __name__ == '__main__':
    main()
