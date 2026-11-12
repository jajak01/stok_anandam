#ifndef RUNNER_STARTUP_LOG_H_
#define RUNNER_STARTUP_LOG_H_

// Menulis log startup ke %LOCALAPPDATA%\Movva\startup_native.log.
// Dipakai untuk mendiagnosa layar blank pada PC lama (release build tidak
// punya console).
void LogStartup(const char* message);

#endif  // RUNNER_STARTUP_LOG_H_
