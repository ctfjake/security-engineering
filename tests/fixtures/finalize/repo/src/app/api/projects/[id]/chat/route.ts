// Fixture: a Next.js dynamic route, so finalize can cite a path with a [id] folder.
export async function POST(req: Request) {
  const { message } = await req.json();
  return Response.json({ reply: await chat(message) });
}
