# /// script
# dependencies = ["grpcio-tools>=1.70,<2"]
# ///
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.request import urlopen
import time
import grpc
import sys
import tempfile
from grpc_tools import protoc

root = Path(__file__).resolve().parent
with tempfile.TemporaryDirectory() as out:
    code = protoc.main(["protoc", f"-I{root}", f"--python_out={out}",
                        f"--grpc_python_out={out}", str(root / "status.proto")])
    if code:
        raise SystemExit(code)
    sys.path.insert(0, out)
    import status_pb2 as messages
    import status_pb2_grpc as api


class Status(api.StatusServicer):
    def Live(self, request, context):
        return self.probe("live")

    def Watch(self, request, context):
        while context.is_active():
            yield self.probe("ready")
            time.sleep(5)

    def Check(self, request, context):
        return self.probe("ready")

    def probe(self, kind):
        try:
            with urlopen("http://127.0.0.1:3000/health/" + kind, timeout=2) as response:
                return messages.Result(ready=response.status == 200)
        except OSError:
            return messages.Result(ready=False)


if __name__ == "__main__":
    server = grpc.server(ThreadPoolExecutor(max_workers=4))
    api.add_StatusServicer_to_server(Status(), server)
    test = "--test" in sys.argv
    port = server.add_insecure_port("127.0.0.1:0" if test else "127.0.0.1:50051")
    server.start()
    if test:
        with grpc.insecure_channel(f"127.0.0.1:{port}") as channel:
            stub = api.StatusStub(channel)
            assert stub.Live(messages.Probe(), timeout=4).ready
            assert stub.Check(messages.Probe(), timeout=4).ready
            stream = stub.Watch(messages.Probe(), timeout=7)
            assert next(stream).ready
            stream.cancel()
        server.stop(0).wait()
    else:
        server.wait_for_termination()
