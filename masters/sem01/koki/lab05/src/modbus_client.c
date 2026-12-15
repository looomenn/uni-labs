#include <modbus.h>
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv) {
	int port = 1502;
	if (argc > 1) {
		port = atoi(argv[1]);
	}

	modbus_t *ctx = modbus_new_tcp("127.0.0.1", port);
	if (ctx == NULL) {
		fprintf(stderr, "failed to create Modbus context: %s\n", modbus_strerror(errno));
		return 1;
	}

	if (modbus_connect(ctx) == -1) {
		fprintf(stderr, "failed to connect: %s\n", modbus_strerror(errno));
		modbus_free(ctx);
		return 1;
	}

	uint16_t registers[5];

	int registerCount = modbus_read_registers(ctx, 0, 5, registers);
	if (registerCount == -1) {
		fprintf(stderr, "failed to read registers: %s\n", modbus_strerror(errno));
		modbus_close(ctx);
		modbus_free(ctx);
		return 1;
	}

	printf("[client:%d] registers:", port);
	for (int i = 0; i < registerCount; i++) {
		printf(" 0x%04X", (unsigned int)registers[i]);
	}
	printf("\n");

	modbus_close(ctx);
	modbus_free(ctx);

	return 0;
}
