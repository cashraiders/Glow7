import { writeFile } from "node:fs/promises";
import { contents } from "./snapshot.ts";

// Run only when preparing the app. A Netlify build must never write outside its directory.
const target = new URL("../../deadmallexplorer/Foundation/LotDeskSeed.json", import.meta.url);
await writeFile(target, contents);
import { copyFile } from "node:fs/promises";
await copyFile(new URL("../test/routes.json", import.meta.url),
  new URL("../../AfterlotTests/DeskRoutes.json", import.meta.url));
