import os
import tempfile
import unittest
from io import BytesIO
from pathlib import Path
from types import SimpleNamespace as NS
from unittest.mock import patch

from PIL import Image
import create_logo_blog as logo


class LogoTests(unittest.TestCase):
    def test_backend(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            env_file = home / '.env'
            env_file.write_text('GOOGLE_API_KEY=filekey\n')
            resolve = lambda env: logo.resolve_backend(env, env_file, home)

            self.assertEqual(resolve({}), ('api', 'API key available', 'filekey'))
            self.assertEqual(resolve({'GEMINI_API_KEY': 'envkey'})[2], 'envkey')
            self.assertEqual(resolve({'GOOGLE_API_KEY': 'g', 'GEMINI_API_KEY': 'm'})[2], 'm')
            self.assertEqual(resolve({'GENAI_BACKEND': 'vertex'})[0], 'vertex')
            self.assertEqual(resolve({'GENAI_BACKEND': 'api'})[2], 'filekey')

            with self.assertRaises(ValueError):
                resolve({'GENAI_BACKEND': 'bad'})
            with self.assertRaises(ValueError):
                resolve({'GOOGLE_APPLICATION_CREDENTIALS': str(home / 'missing')})

            adc_file = home / 'adc.json'
            adc_file.write_text('{}')
            self.assertEqual(
                resolve({'GOOGLE_APPLICATION_CREDENTIALS': str(adc_file)})[:2],
                ('vertex', 'GOOGLE_APPLICATION_CREDENTIALS'),
            )

            config = home / 'config'
            config.mkdir()
            (config / 'application_default_credentials.json').touch()
            self.assertEqual(resolve({'CLOUDSDK_CONFIG': str(config)})[0], 'vertex')

            default = home / '.config/gcloud'
            default.mkdir(parents=True)
            (default / 'application_default_credentials.json').touch()
            self.assertEqual(resolve({})[0], 'vertex')

            env_file.unlink()
            with self.assertRaises(ValueError):
                resolve({'GENAI_BACKEND': 'api'})

    def test_env(self):
        self.assertEqual(
            logo.parse_env_keys(
                'export GEMINI_API_KEY = "a#b" # comment\n'
                "GOOGLE_API_KEY='c#d'\n"
                'OTHER=x\n'
            ),
            {'GEMINI_API_KEY': 'a#b', 'GOOGLE_API_KEY': 'c#d'},
        )
        self.assertEqual(
            logo.parse_env_keys('GEMINI_API_KEY=abc#def # trailing\n'),
            {'GEMINI_API_KEY': 'abc#def'},
        )
        self.assertEqual(
            logo.parse_env_keys('GEMINI_API_KEY=first\nGEMINI_API_KEY=\n'),
            {},
        )
        self.assertEqual(
            logo.parse_env_keys('GOOGLE_API_KEY= # comment\nGEMINI_API_KEY="broken\n'),
            {},
        )

    def test_article_escaped_backticks(self):
        with tempfile.TemporaryDirectory() as tmp:
            article = Path(tmp) / 'sample.ts'
            article.write_text(
                "export const article = {\n"
                "  overviewTitle: 'Sample Title',\n"
                "  overviewDescription: 'Sample Desc',\n"
                "  content: `First half with \\`200 OK\\` and second half.`,\n"
                "};\n",
                encoding='utf-8',
            )
            title, desc, content = logo.extract_article_info(article)
            self.assertEqual(title, 'Sample Title')
            self.assertEqual(desc, 'Sample Desc')
            self.assertIn('200 OK', content)
            self.assertIn('second half.', content)

    def test_quota_and_safe_error(self):
        self.assertFalse(logo.is_permanent_quota_error(Exception('429 transient')))
        self.assertFalse(logo.is_permanent_quota_error(Exception('429 quota exceeded, check your plan and billing details')))
        self.assertFalse(logo.is_permanent_quota_error(Exception('429 limit: 0.5')))
        self.assertTrue(logo.is_permanent_quota_error(Exception('limit: 0')))
        self.assertTrue(logo.is_permanent_quota_error(Exception('Billing disabled for project')))
        self.assertTrue(logo.is_permanent_quota_error(Exception('BILLING_NOT_ACTIVE')))

        secret = 'SUPER_SECRET_KEY_123'
        msg = logo.format_safe_error(RuntimeError(f'failed with key={secret}'), secret=secret)
        self.assertNotIn(secret, msg)
        self.assertIn('RuntimeError', msg)

    def test_numbering(self):
        buffer = BytesIO()
        Image.new('RGB', (2, 2)).save(buffer, format='PNG')
        response = NS(candidates=[NS(content=NS(parts=[NS(inline_data=NS(data=buffer.getvalue()))]))])
        with tempfile.TemporaryDirectory() as tmp:
            self.assertEqual(logo.process_genai_responses([NS(candidates=[]), response], Path(tmp)), 1)
            self.assertTrue((Path(tmp) / 'raw_1.png').is_file())

    def test_prompt_mode_cleans_temp_on_failure(self):
        with tempfile.TemporaryDirectory() as tmp:
            prev_cwd = os.getcwd()
            os.chdir(tmp)
            try:
                with patch.object(logo, 'check_image_tools', return_value=('none', 'none')), \
                     patch.object(logo, 'call_genai_api', return_value=[]):
                    with self.assertRaises(RuntimeError):
                        logo.handle_prompt_mode('test prompt')
                leftovers = list(Path(tmp).glob('.tmp_logo_*'))
                self.assertEqual(leftovers, [])
            finally:
                os.chdir(prev_cwd)

    def test_teaser_creation_raises_on_zero_images(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaises(RuntimeError):
                logo.create_teaser_image(0, Path(tmp), Path(tmp), 'imagemagick', 'imagemagick')


if __name__ == '__main__':
    unittest.main()
