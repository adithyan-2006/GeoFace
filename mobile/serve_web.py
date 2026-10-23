import http.server
import socketserver
import os
import sys

PORT = 3000
WEB_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), 'build', 'web'))

class TeacherHandler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=WEB_DIR, **kwargs)

    def translate_path(self, path):
        clean_path = path.split('?')[0].split('#')[0]
        if clean_path.startswith('/teacher/'):
            clean_path = clean_path[len('/teacher'):]
        elif clean_path == '/teacher':
            clean_path = '/'
        
        local_path = super().translate_path(clean_path)
        if not os.path.exists(local_path) and not '.' in os.path.basename(local_path):
            return os.path.join(WEB_DIR, 'index.html')
            
        return local_path

    def end_headers(self):
        self.send_header('Cache-Control', 'no-cache, no-store, must-revalidate')
        self.send_header('Pragma', 'no-cache')
        self.send_header('Expires', '0')
        self.send_header('Access-Control-Allow-Origin', '*')
        super().end_headers()

def run():
    socketserver.TCPServer.allow_reuse_address = True
    with socketserver.TCPServer(("", PORT), TeacherHandler) as httpd:
        print(f"Serving Flutter Web at http://localhost:{PORT}/ and http://localhost:{PORT}/teacher/")
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            pass

if __name__ == '__main__':
    run()
