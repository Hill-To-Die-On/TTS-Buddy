import { chooseWithPick } from './player.js';

// A desktop assistant as Buddy's player (docs/desktop-assistants.md). It answers the same lettered question a
// local model is asked, through the brain port. A timeout or an invalid answer rejects with a pauseMessage, so
// Buddy pauses exactly as it does for an invalid local-model reply.

export const assistantLabel = 'desktop assistant';

// Said once, when Buddy starts using an assistant.
export const assistantPrivacyLine = "The desktop assistant's provider receives the public state of the table and Buddy's own cards, " +
  "never your hand. Buddy's cards show in the assistant's window and on the question page, so keep those out of sight for a fair game.";

export const brainLine = brain =>
  `Buddy is listening for a desktop assistant on ${brain.url}. Question page for an assistant that clicks: ${brain.pageUrl}`;

export function assistantPlayer({ brain, timeoutMs = 60_000 }) {
  const pick = question => brain.ask(question, { timeoutMs });
  // Chat questions go beside the move question and never replace it (docs/table-chat.md, Voices).
  const talk = typeof brain.askChat === 'function' ? prompt => brain.askChat({ prompt }) : undefined;
  return { label: assistantLabel, kind: 'assistant', pick, choose: snapshot => chooseWithPick(snapshot, pick), ...(talk && { talk }) };
}
