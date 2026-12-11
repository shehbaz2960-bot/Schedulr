"""Optional negative-integrity tests; requires mysql-connector-python.
Run against a dedicated development database with the migration already applied.
All fixture writes are rolled back. No secret is written to disk.
"""
import argparse
import getpass
import uuid

import mysql.connector
from mysql.connector import Error


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--host', default='localhost')
    parser.add_argument('--port', type=int, default=3306)
    parser.add_argument('--user', default='root')
    parser.add_argument('--database', default='schedulr')
    parser.add_argument('--ssl-ca', help='CA certificate file; required for remote hosts')
    args = parser.parse_args()
    if args.host not in ('localhost', '127.0.0.1', '::1') and not args.ssl_ca:
        parser.error('For remote MySQL, supply --ssl-ca to verify the server certificate.')
    tls = ({'ssl_ca': args.ssl_ca, 'ssl_verify_cert': True, 'ssl_verify_identity': True}
           if args.ssl_ca else {})
    conn = mysql.connector.connect(host=args.host, port=args.port, user=args.user,
                                   database=args.database, password=getpass.getpass('MySQL password: '),
                                   autocommit=False, **tls)
    cur = conn.cursor()
    results = []

    def reject(label, sql, params, expected):
        try:
            cur.execute(sql, params)
        except Error as exc:
            passed = exc.errno in expected
            print(f'{"PASS" if passed else "FAIL"}: {label} (MySQL {exc.errno})')
            results.append(passed)
        else:
            print(f'FAIL: {label} (insert unexpectedly succeeded)')
            results.append(False)

    try:
        cur.execute("SET time_zone = '+00:00'")
        cur.execute("SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_ENGINE_SUBSTITUTION'")
        email = f'phase6-{uuid.uuid4()}@example.invalid'
        user_sql = 'INSERT INTO users(display_name,email,password_hash) VALUES (%s,%s,%s)'
        cur.execute(user_sql, ('Fixture', email, 'TEST-ONLY-NOT-A-PASSWORD-HASH'))
        uid = cur.lastrowid
        reject('duplicate email', user_sql, ('Fixture 2', email, 'TEST-ONLY'), {1062})
        scenario_sql = 'INSERT INTO scenarios(user_id,name,kind) VALUES (%s,%s,%s)'
        cur.execute(scenario_sql, (uid, 'Current workspace', 'workspace'))
        sid = cur.lastrowid
        reject('duplicate workspace', scenario_sql, (uid, 'Current workspace', 'workspace'), {1062})
        proc = ('INSERT INTO processes(scenario_id,sort_order,name,arrival_time,burst_time,priority) '
                'VALUES (%s,%s,%s,%s,%s,%s)')
        cur.execute(proc, (sid, 1, 'Fixture job', 0, 2, 1))
        reject('duplicate process position', proc, (sid, 1, 'Duplicate', 0, 2, 1), {1062})
        reject('zero burst', proc, (sid, 2, 'Bad burst', 0, 0, 1), {3819})
        reject('arrival exceeds limit', proc, (sid, 3, 'Bad arrival', 10001, 1, 1), {3819})
        reject('zero priority', proc, (sid, 4, 'Bad priority', 0, 1, 0), {3819})
        reject('invalid challenge expiry', 'INSERT INTO auth_challenges(user_id,purpose,code_digest,created_at,expires_at) '
               "VALUES (%s,'verify_email',RANDOM_BYTES(32),'2026-01-01','2025-01-01')", (uid,), {3819})
        # Find a non-existent scenario ID, using zero if not present in this database.
        cur.execute('SELECT COALESCE(MAX(id),0)+1 FROM scenarios')
        missing_sid = cur.fetchone()[0]
        reject('orphan process', proc, (missing_sid, 1, 'Orphan', 0, 1, 1), {1452})
        batch_sql = "INSERT INTO simulation_batches(user_id,kind,engine_version) VALUES (%s,'simulation','phase5-v1')"
        cur.execute(batch_sql, (uid,))
        b1 = cur.lastrowid
        cur.execute(batch_sql, (uid,))
        b2 = cur.lastrowid
        cur.execute("INSERT INTO simulation_inputs(batch_id,position,name,arrival_time,burst_time,priority) "
                    "VALUES (%s,1,'Fixture',0,2,1)", (b1,))
        cur.execute("INSERT INTO simulation_inputs(batch_id,position,name,arrival_time,burst_time,priority) "
                    "VALUES (%s,2,'Other batch',0,2,1)", (b2,))
        cur.execute('INSERT INTO simulation_runs(batch_id,algorithm,busy_time,idle_time,total_time,average_waiting,'
                    'average_turnaround,average_response,cpu_utilization,throughput,context_switches) '
                    "VALUES (%s,'fcfs',2,0,2,0,2,0,100,0.5,0)", (b1,))
        run = cur.lastrowid
        seg = ('INSERT INTO gantt_segments(batch_id,run_id,segment_order,input_position,start_time,end_time) '
               'VALUES (%s,%s,%s,%s,%s,%s)')
        reject('zero-duration interval', seg, (b1, run, 1, 1, 0, 0), {3819})
        reject('cross-batch process reference', seg, (b1, run, 2, 2, 0, 2), {1452})
        reject('cross-batch run reference', seg, (b2, run, 3, 2, 0, 2), {1452})
        print(f'{sum(results)}/{len(results)} negative checks passed.')
        return 0 if all(results) else 1
    finally:
        conn.rollback()
        cur.close()
        conn.close()


if __name__ == '__main__':
    raise SystemExit(main())
