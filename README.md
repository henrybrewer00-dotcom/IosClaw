# IosClaw

**AI Assistant for Your Phone** -- Private, on-device AI powered by MLX Swift.

## Features

- **On-Device AI**: Runs LLMs locally using Apple's MLX framework. No cloud required.
- **Cloud API Support**: Optional cloud routing via OpenRouter, OpenAI, Anthropic, or custom endpoints.
- **11+ Built-In Tools**: Calendar, Contacts, Reminders, Messages, Scheduling, System Info, Web Search, Flashlight, Clipboard, Calculator, App Launcher, Message History.
- **Actual Web Search**: Fetches and extracts real page content from DuckDuckGo.
- **Voice Input**: On-device speech recognition for hands-free interaction.
- **Agentic Tool Loop**: LLM-driven tool calling with up to 3 rounds of tool use per message.
- **Agent Spawning** (Experimental): Spawn sub-agents for complex multi-step questions.
- **Theme System**: 6 swipeable themes (Default, Midnight, Ocean, Forest, Sunset, Minimal).
- **Thinking Models**: Support for `<think>` tag models with collapsible thought process display.
- **Developer Mode**: Temperature slider, context window control, soul.md override, response stats, cron viewer, experimental toggles.
- **Chat Persistence**: SwiftData-backed chat history with export to text/JSON.
- **Animations**: Spring-based message entrances, send button feedback, badge pulse, slide-in tool pills, with a reduce animations toggle.

## Architecture

| Component | Purpose |
|-----------|---------|
| `ClawEngine` | Main engine -- agentic tool loop, cloud routing, agent spawning |
| `LLMManager` | MLX model lifecycle, dynamic model switching |
| `CloudLLMProvider` | Cloud API streaming (OpenRouter/OpenAI/Anthropic/Custom) |
| `ThemeManager` | Observable theme state with 6 presets |
| `ChatStore` | SwiftData persistence layer |
| `SpeechRecognizer` | On-device voice input |

## Build Instructions

**Requirements:**
- Xcode 26.3+
- iOS 18.0+ deployment target
- macOS with Apple Silicon (for MLX)

**Steps:**
1. Clone the repo: `git clone https://github.com/YOUR_USERNAME/IosClaw.git`
2. Open `IphoneClaw.xcodeproj` in Xcode
3. Select your target device or simulator
4. Build and run (Cmd+R)

The MLX Swift package (`ml-explore/mlx-swift-examples` v2.29.1) will be resolved automatically by SPM.

## Screenshots

*Coming soon*

## License

MIT
