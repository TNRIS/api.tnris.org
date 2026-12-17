
FROM ubuntu:noble

ENV DEBIAN_FRONTEND=noninteractive

# make sure noble universe is available to apt to prevent it being unable to find files
# obsolete
# RUN echo "deb http://ubuntu.com noble universe" >> /etc/apt/sources.list

# Route security updates through https://ubuntu.com to bypass out-of-sync security CDN nodes
RUN sed -i 's|http://security.ubuntu.com/ubuntu|http://archive.ubuntu.com/ubuntu|g' /etc/apt/sources.list.d/ubuntu.sources && \
    apt-get update && apt-get -y upgrade && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        gnupg2 \
        lsb-release \
        ubuntu-keyring \
        python3 \
        python3-pip \
        python3-venv \
        supervisor \
        libpq-dev \
        jq \
        binutils \
        libproj-dev \
        gdal-bin \
        make \
        build-essential \
        libssl-dev \
        zlib1g-dev \
        libbz2-dev \
        libreadline-dev \
        libsqlite3-dev \
        wget \
        llvm \
        libncursesw5-dev \
        xz-utils \
        tk-dev \
        libxml2-dev \
        libxmlsec1-dev \
        libffi-dev \
        liblzma-dev \
        python3-dev \
        git

# Add the official NGINX signing key, repository, and APT pinning
RUN curl -fsSL https://nginx.org/keys/nginx_signing.key | gpg --dearmor \
        -o /usr/share/keyrings/nginx-archive-keyring.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/nginx-archive-keyring.gpg] https://nginx.org/packages/ubuntu $(lsb_release -cs) nginx" \
        > /etc/apt/sources.list.d/nginx.list && \
    printf "Package: *\nPin: origin nginx.org\nPin: release o=nginx\nPin-Priority: 900\n" \
        > /etc/apt/preferences.d/99nginx && \
    apt-get update && apt-get install -y --no-install-recommends \
        nginx=1.30.9* \
    && rm -rf /var/lib/apt/lists/*

# Download and install pyenv 
RUN curl -fsSL https://pyenv.run | bash
SHELL ["/bin/bash", "--login" , "-c"]

# Setup python 3 virtualenv and pyenv
RUN ~/.pyenv/bin/pyenv install 3.12

RUN mkdir /envs
WORKDIR /envs
RUN ~/.pyenv/bin/pyenv local 3.12
RUN python3 -m venv ./data_hub
WORKDIR /
# Cleanup pyenv dep 
RUN apt-get remove -y git

ENV PATH /envs/data_hub/bin:$PATH
# upgrade pip
RUN pip3 install -U pip
RUN python3 --version
RUN pip3 --version
# install wheel
RUN pip3 install wheel

# set aws region
ENV AWS_REGION us-east-1

COPY /docker-entrypoint.sh /
COPY /docker-entrypoint.d/* /docker-entrypoint.d/
ONBUILD COPY /docker-entrypoint.d/* /docker-entrypoint.d/

RUN chmod +x docker-entrypoint.sh
RUN chmod +x docker-entrypoint.d/*.sh

# Setup app
COPY src /src/
RUN pip3 install -r /src/requirements.txt
RUN pip3 install gunicorn

# install awscli
RUN pip3 install awscli --upgrade

# Setup Django environment
ENV PYTHONPATH $PYTHONPATH: /src/data_hub
ENV DJANGO_SETTINGS_MODULE data_hub.production_settings
ENV PYTHONUNBUFFERED=1

# Setup staticfiles
RUN chmod -R 777 /src/data_hub/static

# Setup nginx
RUN rm -f /etc/nginx/conf.d/default.conf && \
    echo "daemon off;" >> /etc/nginx/nginx.conf
COPY django.conf /etc/nginx/conf.d/django.conf

# Setup supervisord
RUN mkdir -p /var/log/supervisor
COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf
COPY gunicorn.conf /etc/supervisor/conf.d/gunicorn.conf

# Create symlinks for nginx logs
RUN ln -sf /dev/stdout /var/log/nginx/access.log \
    && ln -sf /dev/stderr /var/log/nginx/error.log

# Expose port
EXPOSE 1969

# Run entrypoint script
ENTRYPOINT ["/docker-entrypoint.sh"]
