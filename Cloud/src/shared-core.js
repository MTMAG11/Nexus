// The same checks as in every Nexus: the files of the extension, not a copy of them.
import '../../NexusExtension/src/core/util.js'; import '../../NexusExtension/src/core/grades.js'; import '../../NexusExtension/src/core/art-themes.js'; import '../../NexusExtension/src/core/live.js'; import '../../NexusExtension/src/core/worlds.js'; import '../../NexusExtension/src/core/themes.js'; import '../../NexusExtension/src/core/gallery.js';
import '../../NexusExtension/src/core/schoolplan.js'; import '../../NexusExtension/src/core/scrub.js';
export const Themes = globalThis.NexusThemes, Gallery = globalThis.NexusGallery, Plans = globalThis.NexusSchoolPlan, { scrub, personal } = globalThis.NexusScrub;
