FROM --platform=$BUILDPLATFORM python:3.14 AS build

# Install Poetry
RUN curl -sSL https://install.python-poetry.org | python3 - && /root/.local/bin/poetry config virtualenvs.create false && \
    /root/.local/bin/poetry self add poetry-plugin-export

# Copy files
WORKDIR /usr/src/app
COPY po po
COPY pyproject.toml poetry.lock README.md tests.py ./
RUN mkdir scripts
COPY scripts/update_translations.sh scripts/

# Install translation dependencies
RUN /root/.local/bin/poetry install --only=i18n --no-root

# Compile translations
RUN scripts/update_translations.sh

# Generate requirements
RUN /root/.local/bin/poetry export -o requirements.txt --without=dev -E postgres


FROM python:3.14

ENV TINI_VERSION=v0.19.0
ADD https://github.com/krallin/tini/releases/download/${TINI_VERSION}/tini /tini
RUN chmod +x /tini

# Install Calibre from Ubuntu distro
RUN apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends calibre wv && \
    rm -rf /var/lib/apt/lists/*

# Install dependencies
COPY --from=build /usr/src/app/requirements.txt requirements.txt
RUN pip --disable-pip-version-check install --no-cache-dir -r requirements.txt

# Copy files
WORKDIR /usr/src/app
COPY taguette taguette
COPY pyproject.toml poetry.lock README.md tests.py ./

# Install app
RUN pip --disable-pip-version-check install --no-deps -e .

# Copy translation from other stage
COPY --from=build /usr/src/app/taguette/l10n taguette/l10n

# Set up user
RUN mkdir -p /data && \
    useradd -d /data -s /usr/sbin/nologin -u 998 appuser && \
    chown appuser /data

ENV PYTHONFAULTHANDLER=1

USER 998
VOLUME /data
ENV HOME=/data
EXPOSE 7465
ENTRYPOINT ["/tini", "--", "taguette", "--no-browser", "--bind=0.0.0.0"]
CMD []
