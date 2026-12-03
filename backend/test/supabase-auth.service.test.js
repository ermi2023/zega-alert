import { test } from 'node:test';
import assert from 'node:assert/strict';

process.env.SUPABASE_URL = 'https://auth-test.supabase.co';
process.env.SUPABASE_KEY = 'test-publishable-key';

const { sendSupabaseEmailOtp, verifySupabaseEmailOtp } = await import(
  '../src/services/supabase-auth.service.js'
);

test('email OTP requests use Supabase Auth and enable user creation', async (t) => {
  const originalFetch = global.fetch;
  let request;
  global.fetch = async (url, options) => {
    request = { url, options };
    return { ok: true, json: async () => ({}) };
  };
  t.after(() => {
    global.fetch = originalFetch;
  });

  await sendSupabaseEmailOtp('citizen@example.com');

  assert.equal(request.url, 'https://auth-test.supabase.co/auth/v1/otp');
  assert.equal(request.options.headers.apikey, 'test-publishable-key');
  assert.deepEqual(JSON.parse(request.options.body), {
    email: 'citizen@example.com',
    create_user: true,
  });
});

test('email OTP verification confirms the same email with Supabase Auth', async (t) => {
  const originalFetch = global.fetch;
  let request;
  global.fetch = async (url, options) => {
    request = { url, options };
    return {
      ok: true,
      json: async () => ({ user: { email: 'citizen@example.com' } }),
    };
  };
  t.after(() => {
    global.fetch = originalFetch;
  });

  await verifySupabaseEmailOtp('citizen@example.com', '123456');

  assert.equal(request.url, 'https://auth-test.supabase.co/auth/v1/verify');
  assert.deepEqual(JSON.parse(request.options.body), {
    email: 'citizen@example.com',
    token: '123456',
    type: 'email',
  });
});

test('email OTP verification rejects a mismatched Supabase user', async (t) => {
  const originalFetch = global.fetch;
  global.fetch = async () => ({
    ok: true,
    json: async () => ({ user: { email: 'other@example.com' } }),
  });
  t.after(() => {
    global.fetch = originalFetch;
  });

  await assert.rejects(
    verifySupabaseEmailOtp('citizen@example.com', '123456'),
    { statusCode: 400 },
  );
});
