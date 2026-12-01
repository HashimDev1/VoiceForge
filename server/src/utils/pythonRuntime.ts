import fs from 'fs';
import path from 'path';

/** Resolve Python from explicit configuration or common installation locations. */
export function getPythonExecutable(): string {
  const isWindows = process.platform === 'win32';
  const candidates: string[] = [];

  if (process.env.PYTHON_PATH) candidates.push(process.env.PYTHON_PATH);
  if (process.env.VIRTUAL_ENV) {
    candidates.push(path.join(process.env.VIRTUAL_ENV, isWindows ? 'Scripts/python.exe' : 'bin/python'));
  }

  if (isWindows) {
    const localAppData = process.env.LOCALAPPDATA;
    const programFiles = process.env.ProgramFiles;
    if (localAppData) {
      const pythonRoot = path.join(localAppData, 'Programs', 'Python');
      try {
        for (const dir of fs.readdirSync(pythonRoot)) {
          if (/^Python\d/i.test(dir)) candidates.push(path.join(pythonRoot, dir, 'python.exe'));
        }
      } catch {}
      candidates.push(path.join(localAppData, 'Programs', 'Python', 'python.exe'));
    }
    if (programFiles) candidates.push(path.join(programFiles, 'Python312', 'python.exe'));
  } else {
    candidates.push('/usr/bin/python3', '/usr/local/bin/python3');
  }

  const installed = candidates.find((candidate) => path.isAbsolute(candidate) && fs.existsSync(candidate));
  if (installed) return installed;

  // Keep PATH-based lookup as a fallback for virtual environments and managed hosts.
  return isWindows ? 'python' : 'python3';
}
