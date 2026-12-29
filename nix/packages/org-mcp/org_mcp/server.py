"""Private stdio transport. The tunnel client owns remote authentication."""
import asyncio
import logging
import os
import sys

from mcp import types
from mcp.server import Server
from mcp.server.stdio import stdio_server

from .tools import Invalid, READ, TOOLS, WARNING, execute

server = Server("org-mcp", instructions=WARNING)


@server.list_tools()
async def list_tools():
    return [
        types.Tool(name=name, description=description, inputSchema=schema,
                   annotations=types.ToolAnnotations(
                       readOnlyHint=name in READ, destructiveHint=name not in READ,
                       idempotentHint=name != "add_task", openWorldHint=False))
        for name, (description, schema) in TOOLS.items()
    ]


@server.call_tool(validate_input=False)
async def call_tool(name, arguments):
    try:
        # Validate locally to avoid SDK validation diagnostics echoing caller data.
        payload = execute(name, arguments)
        return types.CallToolResult(content=[types.TextContent(type="text", text=payload)])
    except Invalid as exc:
        error = str(exc)
    except Exception:
        error = "Task file unavailable or invalid. Check locally before retrying."
    return types.CallToolResult(isError=True, content=[types.TextContent(type="text", text=error)])


class Output:
    # Each stdio response is bounded. Keep writes serialized on the server thread.
    async def write(self, text):
        sys.stdout.buffer.write(text.encode("utf-8"))

    async def flush(self):
        sys.stdout.buffer.flush()


async def serve():
    # The tunnel gives us a Linux pipe. Use asyncio's pipe reader directly so
    # stdio does not need worker threads or socketpair wakeups.
    stream = asyncio.StreamReader(limit=128 * 1024)
    loop = asyncio.get_running_loop()
    pipe, _ = await loop.connect_read_pipe(lambda: asyncio.StreamReaderProtocol(stream), sys.stdin.buffer)
    try:
        async with stdio_server(stdin=stream, stdout=Output()) as (reader, writer):
            await server.run(reader, writer, server.create_initialization_options())
    finally:
        pipe.close()


def main():
    logging.disable(logging.CRITICAL)
    with open(os.devnull, "w") as null:
        os.dup2(null.fileno(), sys.stderr.fileno())
    asyncio.run(serve())


if __name__ == "__main__":
    main()
