// Entry point for start-buddy.cmd. The launcher logic lives in app.js so it can be tested.
import { runBuddy } from './app.js';

process.exitCode = await runBuddy();
