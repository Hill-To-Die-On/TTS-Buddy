// Entry point for start-buddy.cmd. The launcher logic lives in app.js so it can be tested.
// --ui opens the settings page instead (docs/settings-page.md), with no game needed; buddy-ui.cmd starts it that way.
import { runBuddy } from './app.js';
import { statusPath } from './buddy-status.js';
import { memoryHome } from './game-memory.js';

if (process.argv.includes('--ui')) {
  const { runSettingsPage } = await import('./ui-server.js');
  process.exitCode = await runSettingsPage();
} else {
  // The settings page reads how this Buddy is doing from its status file.
  process.exitCode = await runBuddy({ statusFile: statusPath(memoryHome()) });
}
