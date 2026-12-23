import { handleAPI } from "../../lib/api.ts";

export default async function afterlot(request: Request) {
  return handleAPI(request);
}

export const config = { path: "/api/*" };
