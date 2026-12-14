"""Pair and publish Schedulr snapshots from an authorized Windows PC."""
import argparse
import getpass
import json
import os
from pathlib import Path
import platform
import re
import sys
import time
from urllib.error import HTTPError, URLError
from urllib.request import Request, build_opener, HTTPRedirectHandler
from uuid import UUID

from agent import Collector


class ApiError(Exception):
    def __init__(self, status, code=''):
        self.status = status
        self.code = code
        super().__init__(f'HTTP {status}' + (f' ({code})' if code else ''))


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def load_config(path):
    data = json.loads(Path(path).read_text(encoding='utf-8-sig'))
    url = data['SUPABASE_URL'].rstrip('/')
    key = data['SUPABASE_PUBLISHABLE_KEY']
    if not re.fullmatch(r'https://[a-z0-9-]+\.supabase\.co', url):
        raise ValueError('Expected the HTTPS URL of a hosted Supabase project.')
    if not isinstance(key, str) or not key.startswith('sb_publishable_'):
        raise ValueError('Use the project publishable key (sb_publishable_), never a secret key.')
    return url, key


class Client:
    def __init__(self, url, key):
        self.url, self.key = url, key
        self.opener = build_opener(NoRedirect())

    def post(self, path, payload, access_token=None):
        headers = {'apikey': self.key, 'Content-Type': 'application/json', 'Accept': 'application/json'}
        if access_token:
            headers['Authorization'] = 'Bearer ' + access_token
        req = Request(self.url + path, data=json.dumps(payload, allow_nan=False).encode(),
                      headers=headers, method='POST')
        try:
            with self.opener.open(req, timeout=15) as response:
                raw = response.read()
                return json.loads(raw) if raw else None
        except HTTPError as e:
            # Do not print response bodies: they might contain sensitive information.
            code = ''
            try:
                data = json.loads(e.read())
                candidate = data.get('error_code') or data.get('code') or data.get('error')
                if isinstance(candidate, str) and re.fullmatch(r'[a-zA-Z0-9_]{1,80}', candidate):
                    code = candidate
            except (ValueError, AttributeError):
                pass
            raise ApiError(e.code, code) from None

    def pair(self, pairing_code):
        code = normalize_pairing_code(pairing_code)
        return validate_pair(self.post(
            '/rest/v1/rpc/exchange_monitoring_pairing_code',
            {'p_pairing_code': code},
        ))

    def publish(self, pair, snapshot):
        return self.post('/rest/v1/rpc/publish_monitoring_snapshot',
                         {'p_device_id': pair['device_id'], 'p_device_token': pair['device_token'],
                          'p_snapshot': snapshot})


def normalize_pairing_code(value):
    if not isinstance(value, str):
        raise ValueError('Enter the 16-character pairing code shown in Schedulr.')
    code = value.strip().upper().replace('-', '').replace(' ', '')
    if not re.fullmatch(r'[0-9A-F]{16}', code):
        raise ValueError('Pairing code must contain 16 hexadecimal characters.')
    return code



def validate_pair(pair):
    UUID(pair['device_id'])
    if not re.fullmatch(r'[0-9a-f]{64}', pair['device_token']):
        raise ValueError('Invalid device credential returned by the database.')
    return {k: pair[k] for k in ('device_id', 'device_token')}


def vault():
    # Explicit Windows Credential Manager backend; do not fall back to plaintext.
    from keyring.backends.Windows import WinVaultKeyring
    return WinVaultKeyring()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['pair', 'run', 'forget'])
    parser.add_argument('--config', default=str(Path(__file__).resolve().parent.parent / 'supabase.config.json'))
    parser.add_argument('--interval', type=int, default=5, help='Seconds between uploads (5–60)')
    parser.add_argument('--share-process-list', action='store_true', help='Opt in to sharing running executable names, PIDs, start times, CPU, RAM and I/O for task monitoring')
    parser.add_argument('--once', action='store_true', help='Publish one snapshot, then exit')
    args = parser.parse_args()
    if os.name != 'nt' or platform.system() != 'Windows':
        parser.error('This cloud agent is for Windows only.')
    if not 5 <= args.interval <= 60:
        parser.error('--interval must be between 5 and 60 seconds')
    try:
        url, key = load_config(args.config)
        client = Client(url, key)
        store = vault()
        service, account = 'Schedulr Monitoring Agent', url
        if args.action == 'forget':
            if store.get_password(service, account):
                store.delete_password(service, account)
            print('Local credential removed. To revoke the server token too, disconnect the device in Schedulr.')
            return 0
        if args.action == 'pair':
            print('Pair only a Windows computer you own or are authorized to monitor.')
            print('Pairing a new computer replaces the currently paired computer for this account.')
            print('The agent uploads system metrics and, when enabled, accessible process names/PIDs and resource usage.')
            if input('Type YES to consent and continue: ').strip() != 'YES':
                print('Pairing cancelled.')
                return 0
            pairing_code = getpass.getpass('Enter the one-time pairing code from Schedulr (hidden): ')
            pair = client.pair(pairing_code)
            store.set_password(service, account, json.dumps(pair))
            print('PASS: Device paired. Scoped credential saved in Windows Credential Manager.')
            print('Run the agent with the run command to begin uploading.')
            return 0
        raw = store.get_password(service, account)
        if not raw:
            raise ValueError('No device credential found. Run pair first.')
        pair = validate_pair(json.loads(raw))
        if args.share_process_list:
            print('Task monitoring enabled: sharing executable names, PIDs, start times, CPU, RAM and I/O with your paired account. No paths, command lines or file contents are collected.', flush=True)
        collector = Collector(include_catalog=args.share_process_list)
        print('Cloud monitoring enabled. Press Ctrl+C to stop. No remote commands are supported.', flush=True)
        delay = args.interval
        while True:
            time.sleep(delay)
            snapshot = collector.sample()
            try:
                result = client.publish(pair, snapshot)
                if not isinstance(result, dict) or result.get('accepted') is not True:
                    print('Snapshot not accepted (rate limit or unexpected response).', flush=True)
                    if args.once:
                        return 1
                else:
                    print(f"CLOUD SYNC OK | CPU {snapshot['cpu_percent']:.1f}% | RAM {snapshot['memory_percent']:.1f}% | Disk {snapshot['disk_percent']:.1f}% | Processes {snapshot['process_count']}", flush=True)
                    if args.once:
                        return 0
                delay = args.interval
            except ApiError as e:
                if e.status in (400, 401, 403, 404) and e.code != '429':
                    print(f'Upload rejected: {e}. Verify the migration/configuration; if the device was revoked, pair again.', file=sys.stderr)
                    return 1
                print(f'Upload failed: {e}. Retrying with backoff.', flush=True)
                if args.once:
                    return 1
                delay = min(60, delay * 2)
            except (URLError, TimeoutError, OSError):
                print('Network unavailable. Retrying with backoff.', flush=True)
                if args.once:
                    return 1
                delay = min(60, delay * 2)
    except KeyboardInterrupt:
        print('\nMonitoring stopped.')
        return 0
    except ApiError as e:
        if args.action == 'pair' and e.status in (400, 401, 403, 404):
            print('Pairing code was rejected or has expired. Generate a new code in Schedulr and try again.', file=sys.stderr)
        else:
            print(f'Pairing/API request failed: {e}. Check the project configuration and device pairing.', file=sys.stderr)
        return 1
    except (ValueError, KeyError, OSError, URLError, ImportError) as e:
        # Avoid dumping config values, credentials, or arbitrary API response contents.
        print(f'Unable to complete action ({type(e).__name__}). Check config, pairing and dependencies.', file=sys.stderr)
        return 1
    except Exception as e:
        print(f'Unable to complete action ({type(e).__name__}). Check Windows Credential Manager and local agent.', file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
