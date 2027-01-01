# Workshops

Open **Now** in the menu bar for a quick look at open Claude Code and Codex
sessions. Choose an agent to open its details in **Workshops**. The session
title describes the assignment when available. The activity and timestamp
show the latest action TkTracker could verify. Handle approvals in the
original session.

## Finding an agent

- **Global** shows a preview of each project, with requests first. A room
  preview shows up to six people. Its counts include everyone. Click the
  room to open the project or the session count to compare its teams and
  independent sessions.
- **Live** starts in the Observatory during work hours. It shows confirmed requests, working
  agents and people waiting for their team across the selected sources.
  If every turn has finished, the desk stays empty. Expand **Other sessions**
  to see idle, finished, interrupted or unconfirmed sessions. **Recent changes**
  links to up to six recorded changes in open sessions over the last day.
- **Project rooms** show everyone in that project, six per page. Hover over
  a person or their row to find the match. Select a person for their model,
  latest action and team. From Live, select their project name to see them
  in their own room. Drag to pan, pinch to zoom and use **Fit** to reset.
- **Team** focuses on one lead and its delegates. Choose **Browse teams and
  sessions** for a project overview. The agent menu selects a person within
  that scope. Scene, Activity and Now keep the selected project or team.
- **Now** lists everyone in the current scope. Filter by model or state.
  A project filter is also available when viewing all projects. Filters apply only to this list. Pin a person for quick access
  while exploring other projects.
- **Activity** plots up to twelve recorded changes per agent over a window
  from 15 minutes to 24 hours. An empty stretch means no recorded change.
  **Requests only** narrows the timeline to agents waiting for you.

| Key | Action |
| --- | --- |
| `/` or `⌘K` | Find a project, agent, model or assignment |
| `G` | Compare projects in Global |
| `C` | Open the selected agent’s conversation |
| `⌘F` | Search loaded messages in an open conversation |
| `L` | Return to the first Live page and reset the camera |
| `W` | Expand or leave Now |
| `N` | Jump to the next explicit request across projects |
| `V` | Switch between the scene and activity |
| `←` and `→` | Move between rooms or people |
| `[` and `]` | Rotate the room one step |
| `0` | Reset zoom, angle and pan on this page |
| `Esc` | Go back |

When a delegate has no assignment title, **Lead task** identifies the nearest
available parent task. It describes the team’s context. TkTracker never
infers the delegate’s own instructions from that title.

A raised hand means a tool or lifecycle event explicitly asked for input or
approval. **Waiting for team** means delegated work is still pending.
**Turn complete** means the session can remain open for another request.
**Unavailable** means TkTracker could not confirm the status.

## Visits and conversations

When a lead and a delegate are both visible and working together, one can
walk to the other’s desk. Select a moving person to follow them. The gesture
represents the delegation link. It does not record a chat or a handoff.
Only one person uses the aisle at a time. Reduce Motion keeps everyone seated
or standing in place.

Select **Conversation** on an agent to follow recent user and assistant
messages from its local transcript. Pause updates to read, copy a message,
or use **Load earlier messages** to look further back. The reader works in
12 MiB windows and keeps up to 300 messages. It marks shortened messages.
Search covers loaded messages. The eye button and the account privacy setting
hide conversations along with titles.

- **Reply in Orca** lists open local chats for the same provider. Choose the
  destination by workspace, name and ID. Orca chat IDs differ from provider
  session IDs, so check the destination before sending. **Send** queues behind
  a busy turn. **Steer now** addresses the running turn. An acceptance receipt
  means Orca accepted the request. It does not confirm a reply.
- **Continue** offers a resume command or opens a new Terminal window for a
  supported lead session. Avoid issuing instructions from two windows at once.
  Delegates expose their session ID. Open the lead to resume the parent task.
- A draft can be copied without sending it. **Demo** replies stay inside the
  demo and never call Orca.

## Opening and closing sessions

While Workshops is visible in live mode or the menu is showing Now, the two
views share a local check every two seconds. Two successful checks that no
longer find a session remove it. Silence alone never closes a session. An
unreadable check keeps previously observed agents visible with an uncertain
status. Resuming a session restores the same avatar.

- **Codex** can keep a session loaded after a tab closes. TkTracker checks
  open transcript writers for the current user's Codex processes under enabled
  account roots. It cannot infer tab focus. Completed and nested agents from
  the current run stay with their loaded parent when their own writers close.
  A released agent that stopped mid-turn appears as interrupted. Reviews and
  auto-approval helpers are excluded from the team.
- **Claude Code** requires local `sessions/*.json` metadata. TkTracker checks
  the process and start time to avoid stale files and reused process IDs.
  Subagent transcripts from the current run stay with their parent until it
  closes.

These are local format adapters. Remote processes, unavailable metadata and
provider events absent from the transcript cannot provide every status. In
particular, generic tool calls may show **Using a tool** when their internals or
approval state are not observable. Empty sessions appear once the provider
exposes session metadata or an open transcript.

See the [Codex app-server lifecycle documentation](https://learn.chatgpt.com/docs/app-server#unsubscribe-from-a-loaded-thread).

## Privacy and implementation

Background monitoring keeps activity categories, timestamps and session
metadata in memory. Opening a conversation reads message text separately,
on demand. Neither monitoring nor the reader adds messages to the usage archive.
The reader excludes tool arguments, tool results and reasoning blocks. Only
the reply action passes a draft to the selected local Orca chat. Monitoring
installs no hooks and leaves provider configuration and accounting unchanged.

The eye button hides titles in Workshops. Use the privacy setting to omit
them across the app. **Reduce Motion** stops automatic character motion and
camera transitions. If 3D rendering is unavailable, **Now** and **Activity**
still show the same observations.

## Choosing a room

Open **Scene** and select the house near **Fit**. Choose a room to keep
it for this project and its teams. Live has its own choice. Turn **Automatic**
back on to follow the schedule again. Changing the room keeps the same
people, selected session and conversation.

| Collection | Rooms |
| --- | --- |
| Workspaces | Observatory, Clock Hall, Glasshouse, Archive, Harbor, Sound Studio |
| Home | Lodge, City Loft, Garden Nook, Painter’s Attic, Kyoto House |
| Explore | Reef Station, Orbit Lab, Corner Bakery, Alchemy Tower |

In Reef Station, watch a shoal cross the tank and ripples travel over the
tile. In Painter’s Attic, compare the moving windmill outside with the
painting on the easel. The orbiting satellite, rising oven steam, falling
snow and floating book also follow the décor motion setting.

**Size** works independently of the room choice.

| Size | What changes | When Auto chooses it |
| --- | --- | --- |
| Compact | A smaller room around one full-size desk | Zero or one person |
| Standard | The original floor plan | Two or three people |
| Spacious | Adds a furnished coffee lounge or a garden terrace | Four to six people or more than one page |

In Spacious, use **Side room** to switch extensions. A pinned Compact room
uses Standard while the group needs more desks. The extra space is for
scenery. The six-seat page limit and visit paths stay the same.

### Home offices

**Work hours** defaults to Monday through Friday from 09:00 until 18:00
on the Mac's clock. At 18:00 the room switches home. Edit the start, end
and weekdays, or disable scheduled switching. Overnight shifts count
toward the day they start. Under **Home offices**, choose a room for
07:00 to 18:00 and another for the night. These default to Garden Nook
and City Loft. Selecting the same room twice keeps it all day at home.

Private projects use a home office throughout the day in Automatic.
TkTracker checks for a folder named `private-repositories` in the path.
To change this for any project, use **Treat as a private project** in
**Rooms**. This returns that project to Automatic. The choice only affects
scenery. TkTracker never queries repository permissions. In a mixed Live
room, selecting an agent follows their project. With no selection, the
private rule applies when all visible agents belong to private projects.

### Light and motion

**Lighting** changes the look across rooms. Try Golden hour, Overcast
or Moonlight. Adjust exposure, bounce light, shadows, light shafts and
bloom. Use **Inspect → Beauty** to leave a diagnostic view. Automatic
quality switches with Low Power Mode. Ultra and Cinematic use more GPU
time for reflections and appear only when supported.

The boats in Harbor rock, the fire in Lodge flickers and rain crosses
the windows of City Loft. These are ambient details. Only the roster and
status labels indicate session activity. Switch off **Animate décor while
agents work** to keep just character motion. Quiet rooms stop animating.
Reduce Motion stops both kinds of movement.

## Demo and validation

Turn on **Demo** in the Workshops toolbar. Play or step through sample events,
choose **Teamwork** to watch two visits, or use the demo menu to try 53
agents in one project. Demo data stays out of usage reports.

For development, `swift run TkTracker --workshops-preview` opens the demo.
Render it offscreen with `swift run TkTracker --workshops-snapshot out.png --chrome`.
Add `--agent design` to inspect one delegate, `--mode now` or `--mode activity`
to change views, or `--crowd 49 --agent extra-48` to exercise paging.
Use `--follow --island 0` to see the first project, `--live --agent design`
to focus a request in the Observatory, or `--live-count 0` for a quiet room.
Try `--angle -2` through `--angle 2` to check the five camera positions.

Run `swift test --filter Station` for the scene, navigation and live observations,
and `swift test --filter WorkshopTests` for parsing and session lifecycle.

## Rebuilding the art

The [Metal renderer](rendering.md) and its RealityKit fallback use the same
Blender source and orthographic camera. Room geometry, character joints,
labels and hit areas share the same coordinates.
The menu and roster use portraits rendered from the same character models.
Blender is only needed to regenerate the art. From the repository root, run
the following with Blender on your path.

```sh
for model in room people portraits surfaces; do
  blender -b --factory-startup --python-exit-code 1 --python "Scripts/StationArt/$model.py" || break
done
```

The generated files go in `Sources/TkTracker/Resources/Station3D`.
`make app` checks for the 19 USDZ files, their Metal geometry, the 17
lighting atlases, the shader source and the portrait strip in the bundle.

Use `--global` for the project overview or `--global --follow --island 0` for
a project’s teams and sessions. Use `--team api --moment 6.4` for a desk
visit, or `--chrome --agent api --conversation --reply` for the demo composer.
