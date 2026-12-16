# /// script
# dependencies = ["grpcio-tools>=1.70,<2"]
# ///
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.request import urlopen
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
    def Check(self, request, context):
        try:
            with urlopen("http://127.0.0.1:3000/health/ready", timeout=2) as response:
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
            print(api.StatusStub(channel).Check(messages.Probe(), timeout=4))
        server.stop(0).wait()
    else:
        server.wait_for_termination()
