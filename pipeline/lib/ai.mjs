// The only AI in the system. Used for two things, each once per story or document, and the result is
// saved and served to everyone: viral-story cards and summaries of new local agendas or minutes.
// Without ANTHROPIC_API_KEY both are skipped and the rest of the feed still refreshes.
import { fetchText } from './util.mjs';

export const aiOn = () => !!process.env.ANTHROPIC_API_KEY;

const RULES = `You write for Not The News, a strictly nonpartisan civic app. Describe what happened in plain English for a regular person.
Never say whether something is good or bad. Never characterize a party, person or outlet. Use only facts in the material given.
If something is not in the material, say it is not known. Quote every number exactly as written in the material.`;

/** Ask for JSON and parse it. Returns null on any failure so callers just skip. */
export async function askJSON(task, material, { maxTokens = 900 } = {}) {
  if (!aiOn()) return null;
  try {
    const body = JSON.stringify({
      model: process.env.ANTHROPIC_MODEL || 'claude-haiku-5-5',
      max_tokens: maxTokens,
      system: RULES,
      messages: [{ role: 'user', content: `${task}\n\nReply with one JSON object and nothing else.\n\nMATERIAL:\n${material.slice(0, 60000)}` }],
    });
    const txt = await fetchText('https://api.anthropic.com/v1/messages', {
      method: 'POST', body, timeout: 90000, retries: 1,
      headers: { 'content-type': 'application/json', 'x-api-key': process.env.ANTHROPIC_API_KEY, 'anthropic-version': '2023-06-01' },
    });
    const j = JSON.parse(txt);
    const text = (j.content || []).map(c => c.text || '').join('');
    const m = text.match(/\{[\s\S]*\}/);
    return m ? JSON.parse(m[0]) : null;
  } catch (e) {
    console.warn('ai:', e.message);
    return null;
  }
}
