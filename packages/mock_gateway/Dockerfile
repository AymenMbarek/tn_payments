# Mock of the Flouci and Konnect APIs for offline tests of tn_payments.
#   docker build -t tn-payments-mock packages/mock_gateway
#   docker run --rm -p 8090:8090 -e PUBLIC_URL=http://10.0.2.2:8090 tn-payments-mock
FROM dart:stable AS build
WORKDIR /app
COPY pubspec.yaml ./
RUN dart pub get
COPY . .
RUN dart pub get --offline && dart compile exe bin/mock_gateway.dart -o /app/mock_gateway

FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /app/mock_gateway /app/mock_gateway
ENV PORT=8090
EXPOSE 8090
ENTRYPOINT ["/app/mock_gateway"]
