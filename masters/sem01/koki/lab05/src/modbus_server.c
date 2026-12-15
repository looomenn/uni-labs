#include <modbus.h>
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <unistd.h>

int main(void) {
	modbus_t *ctx = modbus_new_tcp("127.0.0.1", 1502);
	if (ctx == NULL) {
		fprintf(stderr, "failed to create Modbus context: %s\n", modbus_strerror(errno));
		return 1;
	}

	// allocate 10 holding registers
	modbus_mapping_t *mapping = modbus_mapping_new(0, 0, 10, 0);
	if (mapping == NULL) {
		fprintf(stderr, "failed to allocate registers: %s\n", modbus_strerror(errno));
		modbus_free(ctx);
		return 1;
	}

	mapping->tab_registers[0] = 0xCAFE;
	mapping->tab_registers[1] = 0xBABE;
	mapping->tab_registers[2] = 200;
	mapping->tab_registers[3] = 0xDEAD;
	mapping->tab_registers[4] = 0xBEEF;

	int listenFd = modbus_tcp_listen(ctx, 1);
	if (listenFd == -1) {
		fprintf(stderr, "failed to listen: %s\n", modbus_strerror(errno));
		modbus_mapping_free(mapping);
		modbus_free(ctx);
		return 1;
	}

	printf("[server] listening on 127.0.0.1:1502\n");

	if (modbus_tcp_accept(ctx, &listenFd) == -1) {
		fprintf(stderr, "failed to accept connection: %s\n", modbus_strerror(errno));
		close(listenFd);
		modbus_mapping_free(mapping);
		modbus_free(ctx);
		return 1;
	}

	uint8_t request[MODBUS_TCP_MAX_ADU_LENGTH];
	int exitCode = 0;

	for (;;) {
		int requestLength = modbus_receive(ctx, request);
		if (requestLength == -1) {
			break;
		}

		if (requestLength == 0) {
			continue;
		}

		if (modbus_reply(ctx, request, requestLength, mapping) == -1) {
			fprintf(stderr, "failed to send response: %s\n", modbus_strerror(errno));
			exitCode = 1;
			break;
		}
	}

	modbus_close(ctx);
	close(listenFd);
	modbus_mapping_free(mapping);
	modbus_free(ctx);

	return exitCode;
}
