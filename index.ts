import { options, reply, sha256Hex, supabaseAdmin } from '../_shared/core.ts';

// Open poll: anyone may vote once per browser. The browser sends a random
// participant token; only its SHA-256 hash is stored, next to an anonymous vote row.
const PARTICIPANT_RE = /^[A-Za-z0-9_-]{30,100}$/;

Deno.serve(async (req) => {
  const preflight = options(req); if (preflight) return preflight;
  if (req.method !== 'POST') return reply({ error: 'Method not allowed' }, 405, req);
  try {
    const { participant, choice } = await req.json();
    if (typeof participant !== 'string' || !PARTICIPANT_RE.test(participant) || !['agree', 'disagree', 'unsure'].includes(choice)) {
      return reply({ error: 'Invalid response' }, 400, req);
    }
    const { data, error } = await supabaseAdmin.rpc('cast_open_vote', {
      p_participant_hash: await sha256Hex(participant),
      p_choice: choice,
      p_poll_id: 'freedom-of-free-will',
    });
    if (error) throw error;
    if (data === 'closed') return reply({ error: 'The poll is closed' }, 409, req);
    if (data === 'duplicate') return reply({ error: 'You have already voted in this poll from this browser' }, 409, req);
    if (data !== 'accepted') return reply({ error: 'Unable to record response' }, 500, req);
    return reply({ accepted: true }, 200, req);
  } catch (error) {
    console.error('vote submission failed', error instanceof Error ? error.message : 'unknown error');
    return reply({ error: 'Unable to record response' }, 500, req);
  }
});
