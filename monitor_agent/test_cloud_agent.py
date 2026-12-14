import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock

from cloud_agent import Client, load_config, normalize_pairing_code, validate_pair


class CloudTests(unittest.TestCase):
    def setUp(self):
        self.client = Client('https://example.supabase.co', 'sb_publishable_example')
        self.pair = {
            'device_id': '12345678-1234-1234-1234-123456789abc',
            'device_token': 'a' * 64,
        }

    def test_pair_uses_single_use_code_rpc_without_account_password(self):
        self.client.post = Mock(return_value=self.pair)
        self.assertEqual(self.client.pair('abcd-ef12-3456-7890'), self.pair)
        self.client.post.assert_called_once_with(
            '/rest/v1/rpc/exchange_monitoring_pairing_code',
            {'p_pairing_code': 'ABCDEF1234567890'},
        )

    def test_pairing_code_normalization(self):
        self.assertEqual(normalize_pairing_code('ABCD-EF12-3456-7890'), 'ABCDEF1234567890')
        self.assertEqual(normalize_pairing_code(' abcd ef12 3456 7890 '), 'ABCDEF1234567890')

    def test_pairing_code_rejects_invalid_input(self):
        for value in ('', '12345678', 'ABCDEFGHIJKLMNOP', 'ABCDEF123456789G'):
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    normalize_pairing_code(value)

    def test_publish_uses_scoped_credentials_only(self):
        self.client.post = Mock(return_value={'accepted': True})
        snapshot = {'schema_version': 1, 'platform': 'Windows'}
        self.assertTrue(self.client.publish(self.pair, snapshot)['accepted'])
        self.client.post.assert_called_once_with(
            '/rest/v1/rpc/publish_monitoring_snapshot',
            {'p_device_id': self.pair['device_id'], 'p_device_token': self.pair['device_token'],
             'p_snapshot': snapshot},
        )

    def test_pair_validation(self):
        self.assertEqual(validate_pair(self.pair), self.pair)
        with self.assertRaises((ValueError, KeyError)):
            validate_pair({'device_id': 'not-a-uuid', 'device_token': 'bad'})

    def test_config_requires_publishable_key(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'config.json'
            path.write_text(json.dumps({'SUPABASE_URL': 'https://example.supabase.co',
                                        'SUPABASE_PUBLISHABLE_KEY': 'sb_publishable_test'}))
            self.assertEqual(load_config(path), ('https://example.supabase.co', 'sb_publishable_test'))
            path.write_text(json.dumps({'SUPABASE_URL': 'https://example.supabase.co',
                                        'SUPABASE_PUBLISHABLE_KEY': 'service_role_secret'}))
            with self.assertRaises(ValueError):
                load_config(path)


if __name__ == '__main__':
    unittest.main()
