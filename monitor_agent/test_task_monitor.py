import unittest
import json
from unittest.mock import patch
from agent import Collector

class TaskCollectorTests(unittest.TestCase):
    def test_catalog_opt_in_and_real_identity(self):
        plain = Collector().sample()
        self.assertNotIn('process_catalog', plain)
        self.assertEqual(plain['top_cpu'], [])
        self.assertEqual(plain['top_memory'], [])
        expanded = Collector(include_catalog=True).sample()
        self.assertIn('top_cpu', expanded)
        self.assertIn('top_memory', expanded)
        self.assertIn('process_ids_complete', expanded)
        self.assertLessEqual(len(expanded['process_catalog']), 1024)
        self.assertTrue(expanded['process_catalog'])
        self.assertLessEqual(len(json.dumps(expanded).encode()), 524288)
        for row in expanded['process_catalog']:
            self.assertGreater(row['pid'], 0)
            self.assertGreater(row['started_ms'], 0)
            self.assertIn('read_bytes_per_sec', row)
            self.assertIn('write_bytes_per_sec', row)
            self.assertNotIn('cmdline', row)
            self.assertNotIn('exe', row)

    def test_pid_reuse_does_not_reuse_counters(self):
        a = {'pid': 123, 'name': 'demo.exe', 'cpu_seconds': 1.0, 'memory_bytes': 100,
             'read_bytes': 100, 'write_bytes': 200, 'observed_at': 100.0}
        b = dict(a, cpu_seconds=2.0, read_bytes=150, write_bytes=300, observed_at=105.0)
        c = dict(b, observed_at=110.0)
        with patch('agent.process_snapshot', side_effect=[{(123, 1000.0): a}, {(123, 1000.0): b}, {(123, 2000.0): c}]):
            collector = Collector(include_catalog=True)
            first = collector.sample()['process_catalog'][0]
            self.assertEqual(first['read_bytes_per_sec'], 10)
            self.assertEqual(first['write_bytes_per_sec'], 20)
            second = collector.sample()['process_catalog'][0]
            self.assertIsNone(second['cpu_percent'])
            self.assertIsNone(second['read_bytes_per_sec'])
            self.assertNotEqual(first['started_ms'], second['started_ms'])

if __name__ == '__main__': unittest.main()
