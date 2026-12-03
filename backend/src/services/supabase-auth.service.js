import { env } from '../config/env.js';

const authRequest = async (path, body) => {
  if (!env.supabaseUrl || !env.supabaseKey) {
    throw new Error('Supabase Auth is not configured.');
  }

  const response = await fetch(
    `${env.supabaseUrl.replace(/\/+$/, '')}/auth/v1/${path}`,
    {
      method: 'POST',
      headers: {
        apikey: env.supabaseKey,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(10000),
    },
  );

  if (!response.ok) {
    const error = new Error(`Supabase Auth request failed (${response.status}).`);
    error.statusCode = response.status;
    throw error;
  }

  return response.json();
};

export const sendSupabaseEmailOtp = (email) =>
  authRequest('otp', { email, create_user: true });

export const verifySupabaseEmailOtp = async (email, code) => {
  const result = await authRequest('verify', {
    email,
    token: code,
    type: 'email',
  });
  const verifiedEmail = result.user?.email?.toLowerCase();
  if (verifiedEmail !== email.toLowerCase()) {
    const error = new Error('Supabase Auth did not confirm the requested email.');
    error.statusCode = 400;
    throw error;
  }
  return result;
};
