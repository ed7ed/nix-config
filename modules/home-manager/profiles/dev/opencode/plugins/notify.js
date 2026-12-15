// Ring the terminal bell when opencode needs user interaction or finishes a turn.

const bellEvents = new Set([
  "permission.asked",
  "question.asked",
  "session.idle",
  "session.error",
]);

const isChildSession = async (client, sessionID) => {
  if (!client?.session?.get || !sessionID) return false;
  try {
    const res = await client.session.get({ path: { id: sessionID } });
    const session = res?.data ?? res;
    return Boolean(session?.parentID);
  } catch {
    return false;
  }
};

export const NotifyPlugin = async ({ client }) => ({
  event: async ({ event }) => {
    if (!bellEvents.has(event?.type)) return;
    if (
      event.type === "session.idle" &&
      (await isChildSession(client, event.properties?.sessionID))
    ) {
      return;
    }
    process.stdout.write("\x07");
  },
});
